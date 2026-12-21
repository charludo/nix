"""Record and log every Linux-Voice-Assistant activation.

Follows LVA's peripheral WebSocket API for the pipeline events and keeps a
rolling buffer of the microphone, so each activation is saved from a few
seconds before the wake word until the pipeline is idle again:

    <dir>/<YYYY-MM-DD>/<HHMMSS>_<wake word id>.wav
    <dir>/activations.jsonl    one JSON object per activation; audio_start is the wall
                               time of the WAV's first sample (late by pw-record's latency)

With LVA's `wake_word_score` events (`--wake-word-score-floor`), every peak of
a wake word's score is logged too, whether LVA woke up or not, and those at
or above `--record-above` get a clip from `--pre-roll` before the peak's
highest score to `--post-roll` after it:

    <dir>/<YYYY-MM-DD>/<HHMMSS.mmm>_<wake word id>_<score>.wav
    <dir>/scores.jsonl         one JSON object per peak

Day folders older than the retention are deleted; audio is skipped (the log
line is still written) when the disk runs low.
"""

import argparse
import asyncio
import collections
import datetime as dt
import json
import logging
import shutil
import time
import wave
from pathlib import Path

import websockets

RATE = 16000
CHUNK_S = 0.1
CHUNK = int(RATE * CHUNK_S) * 2  # 16-bit mono
MIN_FREE_BYTES = 1 << 30
HISTORY_S = 20  # audio kept for score peaks, which LVA reports after the fact
ORIGINS = {"internal": "Internal", "downloaded": "Download", "custom": "Custom"}

log = logging.getLogger("lva-activation-log")


def write_wav(path: Path, pcm: bytes) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    with wave.open(str(path), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(RATE)
        w.writeframes(pcm)


class WakeWords:
    """Maps the wake word ids LVA reports ("Custom - MWW - Computer") to file ids and phrases."""

    def __init__(self, root: Path | None):
        self.root = root

    def lookup(self, wake_word_id: str) -> tuple[str, str | None]:
        """The file id (`computer`) and the phrase of a reported id; the id itself and None if unknown."""
        for manifest in sorted(self.root.glob("*/*/*.json")) if self.root else []:
            try:
                phrase = json.loads(manifest.read_text(encoding="utf-8"))["wake_word"]
            except (OSError, ValueError, KeyError):
                continue
            engine = "OWW" if manifest.parent.name == "openwakeword" else "MWW"
            origin = ORIGINS.get(manifest.parent.parent.name)
            if (
                " - ".join(part for part in (origin, engine, phrase) if part)
                == wake_word_id
            ):
                return manifest.stem, phrase
        return wake_word_id, None


class Recorder:
    """Microphone via pw-record, with a rolling history and an optional capture."""

    def __init__(self, target: str, pre_roll: float, max_audio: float):
        self.target = target
        self.pre_chunks = int(pre_roll * 10)
        self.history: collections.deque[bytes] = collections.deque(
            maxlen=HISTORY_S * 10
        )
        self.max_chunks = int(max_audio * 10)
        self.capture: list[bytes] | None = None
        self.read_at = 0.0  # wall time the newest chunk arrived, i.e. its end plus pw-record's latency

    async def run(self) -> None:
        while True:
            proc = await asyncio.create_subprocess_exec(
                "pw-record",
                "--target",
                self.target,
                "--rate",
                str(RATE),
                "--channels",
                "1",
                "--format",
                "s16",
                "--raw",
                "-",
                stdout=asyncio.subprocess.PIPE,
            )
            assert proc.stdout
            try:
                while True:
                    chunk = await proc.stdout.readexactly(CHUNK)
                    self.read_at = time.time()
                    self.history.append(chunk)
                    if self.capture is not None and len(self.capture) < self.max_chunks:
                        self.capture.append(chunk)
            except asyncio.IncompleteReadError:
                pass
            code = await proc.wait()
            log.warning("pw-record exited with %s, restarting in 5 s", code)
            self.history.clear()
            await asyncio.sleep(5)

    def start(self) -> float:
        """Begin a capture with the pre-roll; return the wall time of its first sample."""
        self.capture = list(self.history)[-self.pre_chunks :]
        return self.read_at - len(self.capture) * CHUNK_S

    def past(self, start_ago: float, end_ago: float) -> bytes:
        """Audio from `start_ago` to `end_ago` seconds ago (as far as kept)."""
        chunks = list(self.history)
        end = len(chunks) - max(0, round(end_ago * 10))
        begin = max(0, len(chunks) - round(start_ago * 10))
        return b"".join(chunks[begin : max(begin, end)])

    def stop(self) -> bytes:
        data = b"".join(self.capture or [])
        self.capture = None
        return data


class Activation:
    def __init__(self, wake_word_id: str, wake_word: str | None):
        self.at = dt.datetime.now().astimezone()
        self.t0 = time.monotonic()
        self.wake_word_id = wake_word_id
        self.wake_word = wake_word
        self.score: float | None = None
        self.events: list[tuple[str, float]] = [("wake_word_detected", 0.0)]
        self.stt: str | None = None
        self.reply: str | None = None
        self.error: str | None = None
        self.audio_start: float | None = None

    def offset(self) -> float:
        return round(time.monotonic() - self.t0, 2)


class Log:
    def __init__(
        self, args: argparse.Namespace, recorder: Recorder, wake_words: WakeWords
    ):
        self.dir = Path(args.dir)
        self.pre_roll = args.pre_roll
        self.post_roll = args.post_roll
        self.record_above = args.record_above
        self.max_activation = args.max_activation
        self.retention = dt.timedelta(days=args.retention_days)
        self.recorder = recorder
        self.wake_words = wake_words
        self.current: Activation | None = None

    def on_event(self, event: str, data: dict) -> None:
        loop = asyncio.get_running_loop()
        if event == "wake_word_score":
            self.on_score(data)
            return
        if event == "wake_word_detected":
            if self.current:
                self.finish(self.current)
            wake_word_id, phrase = self.wake_words.lookup(
                data.get("wake_word_id") or "unknown"
            )
            self.current = Activation(wake_word_id, phrase)
            self.current.audio_start = self.recorder.start()
            act = self.current
            loop.call_later(self.max_activation, self.finish, act)
            return
        act = self.current
        if act is None or event == "snapshot":
            return
        act.events.append((event, act.offset()))
        if event == "stt_text":
            act.stt = data.get("text")
        elif event == "tts_text":
            act.reply = data.get("text")
        elif event == "pipeline_error":
            act.error = data.get("reason")
        elif event in ("idle", "disconnected"):
            if event == "disconnected":
                act.error = act.error or "disconnected"
            loop.call_later(self.post_roll, self.finish, act)

    def on_score(self, data: dict) -> None:
        score = data.get("score") or 0.0
        wake_word_id = self.wake_words.lookup(data.get("id") or "unknown")[0]
        threshold = data.get("threshold")
        ago = data.get("ago_s") or 0.0
        at = dt.datetime.now().astimezone() - dt.timedelta(seconds=ago)
        received = time.monotonic()
        act = self.current
        if (
            act
            and act.wake_word_id == wake_word_id
            and threshold is not None
            and score > threshold
        ):
            act.score = max(act.score or 0.0, score)
        entry = {
            "time": at.isoformat(timespec="milliseconds"),
            "wake_word_id": wake_word_id,
            "score": score,
            "threshold": threshold,
            "above_threshold": threshold is not None and score > threshold,
            "duration_s": data.get("duration_s"),
            "audio": None,
        }
        if score < self.record_above:
            self.append("scores.jsonl", entry)
            return

        def save() -> None:
            # Seconds since the highest score, now that the post-roll is in.
            since = time.monotonic() - received + ago
            pcm = self.recorder.past(since + self.pre_roll, since - self.post_roll)
            if pcm and shutil.disk_usage(self.dir).free > MIN_FREE_BYTES:
                name = f"{at.strftime('%H%M%S.%f')[:-3]}_{entry['wake_word_id']}_{score:.2f}.wav"
                path = self.dir / at.strftime("%Y-%m-%d") / name
                write_wav(path, pcm)
                entry["audio"] = str(path.relative_to(self.dir))
            self.append("scores.jsonl", entry)

        asyncio.get_running_loop().call_later(max(0.0, self.post_roll - ago), save)

    def append(self, name: str, entry: dict) -> None:
        with open(self.dir / name, "a", encoding="utf-8") as f:
            f.write(json.dumps(entry, ensure_ascii=False) + "\n")

    def finish(self, act: Activation) -> None:
        if act is not self.current:
            return  # already written
        self.current = None
        pcm = self.recorder.stop()
        audio = audio_start = None
        if pcm and shutil.disk_usage(self.dir).free > MIN_FREE_BYTES:
            path = (
                self.dir
                / act.at.strftime("%Y-%m-%d")
                / f"{act.at.strftime('%H%M%S')}_{act.wake_word_id}.wav"
            )
            write_wav(path, pcm)
            audio = str(path.relative_to(self.dir))
            if act.audio_start:
                start = dt.datetime.fromtimestamp(act.audio_start).astimezone()
                audio_start = start.isoformat(timespec="milliseconds")
        entry = {
            "time": act.at.isoformat(timespec="seconds"),
            "wake_word_id": act.wake_word_id,
            "wake_word": act.wake_word,
            "score": act.score,
            "stt": act.stt,
            "reply": act.reply,
            "error": act.error,
            "duration_s": act.offset(),
            "events": act.events,
            "audio": audio,
            "audio_start": audio_start,
        }
        self.append("activations.jsonl", entry)
        log.info("%s %s: %r", entry["time"], act.wake_word_id, act.stt)
        self.prune()

    def prune(self) -> None:
        cutoff = (dt.date.today() - self.retention).isoformat()
        for day in self.dir.iterdir():
            if day.is_dir() and day.name < cutoff:
                shutil.rmtree(day)


async def follow(url: str, on_event) -> None:
    while True:
        try:
            async with websockets.connect(url) as ws:
                log.info("connected to %s", url)
                async for raw in ws:
                    msg = json.loads(raw)
                    on_event(msg.get("event"), msg.get("data") or {})
        except (OSError, websockets.ConnectionClosed) as e:
            log.warning("peripheral API: %s, reconnecting in 5 s", e)
        await asyncio.sleep(5)


async def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--url", default="ws://127.0.0.1:6055")
    p.add_argument("--target", required=True, help="PipeWire node of the microphone")
    p.add_argument("--dir", required=True)
    p.add_argument(
        "--wake-word-root-dir",
        type=Path,
        help="LVA's wake word root, to report wake words by their file id",
    )
    p.add_argument(
        "--pre-roll", type=float, default=4.0, help="seconds kept before the wake word"
    )
    p.add_argument(
        "--post-roll",
        type=float,
        default=1.5,
        help="seconds kept after the pipeline is idle, or after a score peak",
    )
    p.add_argument(
        "--record-above",
        type=float,
        default=0.2,
        help="save a clip of every score peak at or above this",
    )
    p.add_argument(
        "--max-audio", type=float, default=30.0, help="longest recording per activation"
    )
    p.add_argument(
        "--max-activation",
        type=float,
        default=120.0,
        help="give up waiting for idle after this",
    )
    p.add_argument("--retention-days", type=int, default=30)
    args = p.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    Path(args.dir).mkdir(parents=True, exist_ok=True)

    recorder = Recorder(args.target, args.pre_roll, args.max_audio)
    activations = Log(args, recorder, WakeWords(args.wake_word_root_dir))
    await asyncio.gather(recorder.run(), follow(args.url, activations.on_event))


if __name__ == "__main__":
    asyncio.run(main())
