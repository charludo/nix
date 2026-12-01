"""The German time reader, against Duckling's answers recorded in
`duckling_de.json` (at Wednesday, 2026-10-28 14:00 in Berlin).

With DUCKLING_URL set, Duckling is asked instead and the recording updated:
  DUCKLING_URL=http://127.0.0.1:8000 python -m pytest tests
"""

import asyncio
import json
import os
import urllib.parse
import urllib.request
from datetime import datetime, timedelta
from pathlib import Path
from zoneinfo import ZoneInfo

import pytest

from duckling.times import de, reader_for

TZ = "Europe/Berlin"
NOW = datetime(2026, 10, 28, 14, 0, tzinfo=ZoneInfo(TZ))
RECORDING = Path(__file__).with_name("duckling_de.json")
LIVE = os.environ.get("DUCKLING_URL")


class Duckling:
    def __init__(self) -> None:
        self.answers = json.loads(RECORDING.read_text()) if RECORDING.exists() else {}
        self.changed = False

    async def __call__(self, text: str, locale: str, dims: list[str]) -> list[dict]:
        key = f"{locale} {','.join(dims)} {text}"
        if LIVE:
            data = urllib.parse.urlencode(
                {
                    "text": text,
                    "locale": locale,
                    "tz": TZ,
                    "reftime": str(int(NOW.timestamp() * 1000)),
                    "dims": json.dumps(dims),
                }
            ).encode()
            with urllib.request.urlopen(LIVE.rstrip("/") + "/parse", data) as resp:
                answer = json.load(resp)
            if self.answers.get(key) != answer:
                self.answers[key] = answer
                self.changed = True
        assert key in self.answers, f"not recorded: {key!r} (run with DUCKLING_URL)"
        return self.answers[key]


@pytest.fixture(scope="module")
def duckling():
    d = Duckling()
    yield d
    if d.changed:
        RECORDING.write_text(json.dumps(d.answers, indent=1, sort_keys=True, ensure_ascii=False))


def at(day, hour, minute=0):
    return datetime(2026, 10, day, hour, minute, tzinfo=ZoneInfo(TZ))


def test_reader_for():
    assert reader_for("de-DE") is de.read_time
    assert reader_for("fr") is None


@pytest.mark.parametrize(
    ("text", "past", "start", "end", "grain"),
    [
        # Duckling alone: tomorrow at 4 ("morgen um 4").
        ("heute Morgen um 4 Uhr", True, at(28, 4), at(28, 5), "hour"),
        ("um 4 Uhr", True, at(28, 4), at(28, 5), "hour"),
        ("um 4 Uhr", False, at(28, 16), at(28, 17), "hour"),
        ("in drei Stunden", False, at(28, 17), at(28, 17, 1), "minute"),
        ("heute", True, at(28, 0), at(29, 0), "day"),
        ("gestern Abend", True, at(27, 18), at(28, 0), "interval"),
        # Stepped back a week, across the change to winter time.
        ("am Samstag", True, at(24, 0), at(25, 0), "day"),
        ("am Samstag", False, at(31, 0), datetime(2026, 11, 1, tzinfo=ZoneInfo(TZ)), "day"),
        # As closest_intent passes it on: "am 3.11." without its dots.
        ("am 3 11", False, datetime(2026, 11, 3, tzinfo=ZoneInfo(TZ)), None, "day"),
        ("heute Nacht", True, at(27, 21), at(28, 9), "night"),
        ("heute Nacht", False, at(28, 21), at(29, 9), "night"),
        ("letzte Nacht", True, at(27, 21), at(28, 9), "night"),
        ("morgen Nacht", False, at(29, 21), at(30, 9), "night"),
    ],
)
def test_read_time(duckling, text, past, start, end, grain):
    span = asyncio.run(de.read_time(text, duckling, NOW, past))
    assert (span.reason, span.start, span.grain) == (None, start, grain)
    if end is not None:
        assert span.end == end


@pytest.mark.parametrize(("text", "reason"), [("irgendwann", "no time"), ("Oh fuck", "no time")])
def test_read_time_not_understood(duckling, text, reason):
    assert asyncio.run(de.read_time(text, duckling, NOW)).reason == reason


@pytest.mark.parametrize(
    ("now", "text", "start"),
    [
        # During a night, "heute Nacht" is that one, "letzte Nacht" the one before.
        (at(28, 23), "heute Nacht", at(28, 21)),
        (at(29, 2), "heute Nacht", at(28, 21)),
        (at(28, 23), "letzte Nacht", at(27, 21)),
        (at(28, 23), "morgen Nacht", at(29, 21)),
    ],
)
def test_nights(now, text, start):
    async def no_duckling(*_):
        raise AssertionError("nights are not Duckling's")

    for past in (False, True):
        span = asyncio.run(de.read_time(text, no_duckling, now, past))
        assert (span.start, span.end - span.start) == (start, timedelta(hours=12))
