"""Record a microphone continuously into gapless FLAC files of a fixed length.

Each file is named by the wall time its first sample was captured, to the
millisecond: <dir>/<YYYY-MM-DDTHHMMSS.mmm+zzzz>.flac. That time comes from
PulseAudio's latency report after every block (the next unread sample was
captured that long ago), so neither the start of the process nor any buffering
shifts it, and the next file begins with the sample after the last one.
"""

import argparse
import datetime as dt
import logging
import shutil
import signal
import sys
import time
from pathlib import Path

import soundcard
import soundfile

RATE = 16000
BLOCK = RATE // 10

log = logging.getLogger("room-recorder")


def file_name(captured: float) -> str:
    at = dt.datetime.fromtimestamp(captured).astimezone()
    return f"{at.strftime('%Y-%m-%dT%H%M%S')}.{at.microsecond // 1000:03d}{at.strftime('%z')}.flac"


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--source", required=True, help="PulseAudio source name of the microphone"
    )
    parser.add_argument("--dir", required=True, type=Path)
    parser.add_argument("--file-seconds", type=float, default=600)
    parser.add_argument("--min-free-gb", type=float, default=2)
    args = parser.parse_args()
    logging.basicConfig(level=logging.INFO, format="%(levelname)s %(message)s")
    # Close the open file on systemd's stop, or its FLAC header stays unfinished.
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(0))

    per_file = int(args.file_seconds * RATE)
    mic = soundcard.get_microphone(args.source)
    out = None
    written = 0
    try:
        with mic.recorder(samplerate=RATE, channels=1, blocksize=BLOCK) as recorder:
            while True:
                block = recorder.record(BLOCK)
                captured = time.time() - recorder.latency - len(block) / RATE
                if out is None or written >= per_file:
                    if out is not None:
                        out.close()
                    if shutil.disk_usage(args.dir).free < args.min_free_gb * 2**30:
                        log.warning("under %s GB free, stopping", args.min_free_gb)
                        return
                    path = args.dir / file_name(captured)
                    out = soundfile.SoundFile(
                        path, "w", RATE, 1, "PCM_16", format="FLAC"
                    )
                    written = 0
                    log.info("recording %s", path.name)
                out.write(block.reshape(-1))
                written += len(block)
    finally:
        if out is not None:
            out.close()


if __name__ == "__main__":
    main()
