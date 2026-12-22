"""Log every Assist pipeline run of the configured satellites, from Home Assistant's own debug data.

Per satellite one file, in the field set of lva-activation-log's activations.jsonl:

    <dir>/<satellite>/activations.jsonl

Home Assistant keeps the last runs of each pipeline; they are fetched over the websocket
(`assist_pipeline/pipeline/list`, `pipeline_debug/list`, `pipeline_debug/get`) whenever a configured
satellite changes state and every `POLL_SECONDS`. A run is written once, after its `run-end`.
"""

import argparse
import asyncio
import datetime as dt
import itertools
import json
import logging
import os
from pathlib import Path

import websockets

DUPLICATE = "duplicate_wake_up_detected"
URL = "ws://127.0.0.1:8123/api/websocket"
RETENTION_DAYS = 365
POLL_SECONDS = 15

log = logging.getLogger("ha-activation-log")


class WakeWords:
    """Wake word display names the satellites announced with `esphome.wake_word_detected`, joined to their next run.

    Home Assistant records no phrase for a wake word the device detected itself, so the firmware fires that event
    just before it starts the run.
    """

    EVENT = "esphome.wake_word_detected"
    BEFORE = dt.timedelta(seconds=5)
    AFTER = dt.timedelta(seconds=1)

    def __init__(self, ids: dict[str, str]):
        """`ids` maps a wake word's display name (the event's `wake_word`) to its model id."""
        self.ids = ids
        self.heard: dict[str, list[tuple[dt.datetime, str]]] = {}

    def hear(self, event: dict) -> None:
        data = event.get("data") or {}
        if not data.get("satellite") or not data.get("wake_word"):
            return
        at = dt.datetime.fromisoformat(event["time_fired"])
        detections = self.heard.setdefault(data["satellite"], [])
        detections.append((at, data["wake_word"]))
        del detections[:-20]

    def lookup(
        self, satellite: str, run_start: dt.datetime
    ) -> tuple[str | None, str | None]:
        """(name, id) of the satellite's latest detection around the run's start, else (None, None)."""
        for at, name in reversed(self.heard.get(satellite, [])):
            if run_start - self.BEFORE <= at <= run_start + self.AFTER:
                return name, self.ids.get(name, name)
        return None, None


def satellite_of(satellite_id: str | None, satellites: list[str]) -> str | None:
    """The configured satellite a pipeline's `satellite_id` (`assist_satellite.satellite_x`) belongs to."""
    if not satellite_id:
        return None
    slug = satellite_id.split(".", 1)[-1]
    for name in satellites:
        if slug == name.replace("-", "_"):
            return name
    return None


def run_to_entry(
    events: list[dict], satellites: list[str], wake_words: WakeWords
) -> tuple[str, dict] | None:
    """The satellite and log line of a finished run; None while it runs or if no configured satellite owns it."""
    by_type: dict[str, dict] = {}
    for event in events:
        by_type.setdefault(event["type"], event)
    start = by_type.get("run-start")
    if start is None or "run-end" not in by_type:
        return None
    data = start.get("data") or {}
    satellite = satellite_of(data.get("satellite_id"), satellites)
    if satellite is None:
        return None

    t0 = dt.datetime.fromisoformat(start["timestamp"])

    def offset(event: dict) -> float:
        return round(
            (dt.datetime.fromisoformat(event["timestamp"]) - t0).total_seconds(), 3
        )

    def output(kind: str, *path: str):
        value = (by_type.get(kind) or {}).get("data") or {}
        for key in path:
            value = value.get(key) if isinstance(value, dict) else None
        return value

    name, wake_word_id = wake_words.lookup(satellite, t0)
    codes = [
        (event.get("data") or {}).get("code")
        for event in events
        if event["type"] == "error"
    ]
    duplicate = DUPLICATE in codes
    errors = [code for code in codes if code and code != DUPLICATE]
    last = by_type.get("tts-end") or events[-1]
    entry = {
        "time": start["timestamp"],
        "wake_word_id": wake_word_id,
        "wake_word": name,
        "score": None,
        "stt": output("stt-end", "stt_output", "text"),
        "reply": output(
            "intent-end", "intent_output", "response", "speech", "plain", "speech"
        ),
        "error": None if duplicate or not errors else errors[0],
        "duplicate": duplicate,
        "duration_s": offset(last),
        "events": [[event["type"], offset(event)] for event in events],
        "audio": None,
        "audio_start": None,
        "run_id": None,
        "source": "ha",
    }
    return satellite, entry


class Store:
    def __init__(self, directory: Path, retention_days: int):
        self.dir = directory
        self.retention = dt.timedelta(days=retention_days)
        self.seen: set[str] = set()
        for path in self.dir.glob("*/activations.jsonl"):
            for line in path.read_text(encoding="utf-8").splitlines():
                try:
                    self.seen.add(json.loads(line)["run_id"])
                except (ValueError, KeyError, TypeError):
                    continue

    def add(self, satellite: str, run_id: str, entry: dict) -> bool:
        """Append the run unless it was written before."""
        if run_id in self.seen:
            return False
        entry = {**entry, "run_id": run_id}
        path = self.dir / satellite / "activations.jsonl"
        path.parent.mkdir(parents=True, exist_ok=True)
        with open(path, "ab+") as f:
            f.seek(0, os.SEEK_END)
            torn = f.tell() > 0 and (f.seek(-1, os.SEEK_END), f.read(1))[1] != b"\n"
            line = json.dumps(entry, ensure_ascii=False) + "\n"
            f.write((b"\n" if torn else b"") + line.encode("utf-8"))
        self.seen.add(run_id)
        return True

    def prune(self, now: dt.datetime) -> None:
        cutoff = now - self.retention
        for path in self.dir.glob("*/activations.jsonl"):
            lines = path.read_text(encoding="utf-8").splitlines()
            kept = [line for line in lines if self.recent(line, cutoff)]
            if len(kept) != len(lines):
                tmp = path.with_name(path.name + ".tmp")
                tmp.write_text("".join(line + "\n" for line in kept), encoding="utf-8")
                os.replace(tmp, path)

    @staticmethod
    def recent(line: str, cutoff: dt.datetime) -> bool:
        try:
            return dt.datetime.fromisoformat(json.loads(line)["time"]) >= cutoff
        except (ValueError, KeyError, TypeError):
            return True


class Client:
    def __init__(self, ws, entity_ids: set[str] | None = None):
        self.ws = ws
        self.entity_ids = entity_ids
        self.closed = False
        self.ids = itertools.count(1)
        self.pending: dict[int, asyncio.Future] = {}
        self.events: asyncio.Queue[dict] = asyncio.Queue()

    @classmethod
    async def connect(
        cls, url: str, token: str, entity_ids: set[str] | None = None
    ) -> "Client":
        ws = await websockets.connect(url, max_size=None)
        json.loads(await ws.recv())  # auth_required
        await ws.send(json.dumps({"type": "auth", "access_token": token}))
        reply = json.loads(await ws.recv())
        if reply.get("type") != "auth_ok":
            raise PermissionError(f"Home Assistant refused the token: {reply}")
        return cls(ws, entity_ids)

    async def reader(self) -> None:
        try:
            async for raw in self.ws:
                try:
                    msg = json.loads(raw)
                    if msg.get("type") == "event":
                        event = msg["event"]
                        if (
                            event["event_type"] != "state_changed"
                            or self.entity_ids is None
                            or event["data"].get("entity_id") in self.entity_ids
                        ):
                            self.events.put_nowait(event)
                    elif msg.get("id") in self.pending:
                        self.pending.pop(msg["id"]).set_result(msg)
                except (ValueError, KeyError, TypeError, AttributeError):
                    log.exception("ignoring malformed message")
        finally:
            self.closed = True
            for future in self.pending.values():
                if not future.done():
                    future.set_exception(ConnectionError("websocket closed"))
            self.pending.clear()

    async def call(self, **command):
        if self.closed:
            raise ConnectionError("websocket closed")
        msg_id = next(self.ids)
        future = asyncio.get_running_loop().create_future()
        self.pending[msg_id] = future
        await self.ws.send(json.dumps({"id": msg_id, **command}))
        reply = await future
        if not reply.get("success"):
            raise RuntimeError(f"{command['type']}: {reply.get('error')}")
        return reply.get("result")


async def collect(client: Client, args, store: Store, wake_words: WakeWords) -> int:
    written = 0
    pipelines = (await client.call(type="assist_pipeline/pipeline/list"))["pipelines"]
    for pipeline in pipelines:
        runs = (
            await client.call(
                type="assist_pipeline/pipeline_debug/list", pipeline_id=pipeline["id"]
            )
        )["pipeline_runs"]
        for run in runs:
            run_id = run["pipeline_run_id"]
            if run_id in store.seen:
                continue
            try:
                events = (
                    await client.call(
                        type="assist_pipeline/pipeline_debug/get",
                        pipeline_id=pipeline["id"],
                        pipeline_run_id=run_id,
                    )
                )["events"]
            except RuntimeError:
                continue  # dropped from HA's history in between
            try:
                result = run_to_entry(events, args.satellite, wake_words)
                if result is None:
                    if events and not any(e["type"] == "run-end" for e in events):
                        continue  # still running; look again next time
                    store.seen.add(run_id)  # another device's run
                    continue
                written += store.add(result[0], run_id, result[1])
            except (KeyError, ValueError, TypeError, AttributeError):
                log.exception("skipping malformed run %s", run_id)
                store.seen.add(run_id)
    return written


async def session(args, store: Store, wake_words: WakeWords) -> None:
    token = Path(args.token_file).read_text(encoding="utf-8").strip()
    slugs = {"assist_satellite." + n.replace("-", "_") for n in args.satellite}
    client = await Client.connect(URL, token, slugs)
    reader = asyncio.create_task(client.reader())
    try:
        for event_type in ("state_changed", WakeWords.EVENT):
            await client.call(type="subscribe_events", event_type=event_type)
        last_prune = None
        while True:
            now = dt.datetime.now().astimezone()
            if last_prune is None or now - last_prune > dt.timedelta(days=1):
                store.prune(now)
                last_prune = now
            await collect(client, args, store, wake_words)
            try:
                heard = [await asyncio.wait_for(client.events.get(), POLL_SECONDS)]
            except TimeoutError:
                heard = []
            while not client.events.empty():
                heard.append(client.events.get_nowait())
            for event in heard:
                if event["event_type"] == WakeWords.EVENT:
                    wake_words.hear(event)
            if reader.done():
                reader.result()
                raise ConnectionError("websocket closed")
    finally:
        reader.cancel()
        await client.ws.close()


async def main_async(args) -> None:
    store = Store(Path(args.dir), RETENTION_DAYS)
    wake_words = WakeWords(
        {name: id for id, name in (pair.split("=", 1) for pair in args.wake_word)}
    )
    while True:
        try:
            await session(args, store, wake_words)
        except (
            OSError,
            ConnectionError,
            websockets.WebSocketException,
            RuntimeError,
        ) as e:
            log.warning("%s, reconnecting in 10 s", e)
            await asyncio.sleep(10)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("--token-file", required=True)
    p.add_argument("--dir", required=True)
    p.add_argument(
        "--satellite",
        action="append",
        required=True,
        help="satellite name, e.g. satellite-wohnzimmer",
    )
    p.add_argument(
        "--wake-word",
        action="append",
        default=[],
        metavar="ID=NAME",
        help="model id of a wake word display name (the event's wake_word)",
    )
    args = p.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    asyncio.run(main_async(args))


if __name__ == "__main__":
    main()
