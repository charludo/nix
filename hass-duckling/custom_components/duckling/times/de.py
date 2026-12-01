"""German: when a question is about.

Before Duckling, what it misreads is repaired ("heute Morgen um 4" is not
tomorrow at 4, a time split by a voice pipeline gets its colon back), and
nights are read here: Duckling's "heute Nacht" is today 0:00-4:00.
"""

from __future__ import annotations

import re
from datetime import datetime, timedelta

from ..client import Ask
from . import Span

LOCALE = "de_DE"

# Voice pipelines may turn punctuation into spaces (closest_intent does):
# "3,5 Minuten" arrives as "3 5 Minuten", "am 3.11." as "am 3 11", "8.30 Uhr"
# as "8 30 Uhr". Duckling reads a split clock time only right after "um"
# ("um 6 30"), not "für 8 30 Uhr morgens", so it gets its colon back unless
# a duration follows ("2 30 Minuten" is not a time).
_SPLIT_DECIMAL = re.compile(r"\b(\d+) (\d) (sekunden?|minuten?|stunden?)\b", re.I)
_SPLIT_DATE = re.compile(r"\bam (\d{1,2}) (\d{1,2})\b", re.I)
_SPLIT_CLOCK = re.compile(
    r"\b([01]?\d|2[0-3]) ([0-5]\d)\b(?!\s*(?:sekunden?|minuten?|stunden?|tagen?)\b)", re.I
)


# "heute Morgen" is this morning, but Duckling reads "heute morgen um 4" as
# tomorrow at 4 ("morgen um 4" is the longer match).
_THIS_MORNING = re.compile(r"\b(heute|gestern|vorgestern)\s+morgen\b", re.I)


def repair(text: str) -> str:
    text = _THIS_MORNING.sub(r"\1 früh", text)
    text = _SPLIT_DECIMAL.sub(r"\1,\2 \3", text)
    text = _SPLIT_DATE.sub(r"am \1.\2.", text)
    return _SPLIT_CLOCK.sub(r"\1:\2", text)


def _times(entities: list[dict]) -> list[dict]:
    """The (non-latent) time entities, longest first."""
    found = [e for e in entities if e["dim"] == "time" and not e.get("latent")]
    return sorted(found, key=lambda e: e["start"] - e["end"])


def _span_end(start: datetime, grain: str) -> datetime:
    """The end of the `grain` ("day", "week", …) that begins at `start`."""
    if grain == "month":
        return start.replace(year=start.year + start.month // 12, month=start.month % 12 + 1)
    if grain == "year":
        return start.replace(year=start.year + 1)
    steps = {"second": 1, "minute": 60, "hour": 3600, "day": 86400, "week": 7 * 86400}
    return start + timedelta(seconds=steps.get(grain, 86400))


# Nights as said, by which one: the one on now (or the next / the last),
# the one before it, the one after. Duckling's "heute Nacht" is today
# 0:00-4:00, already past in the afternoon.
NIGHT_START, NIGHT_END = 21, 9
_NIGHTS = [
    (re.compile(r"\b(?:letzte|vergangene|gestern)\s+nacht\b", re.I), -1),
    (re.compile(r"\bmorgen\s+nacht\b", re.I), 1),
    (re.compile(r"\b(?:heute|diese|in der)\s+nacht\b|\bnachts\b", re.I), 0),
]


def _night(text: str, now: datetime, past: bool) -> tuple[datetime, datetime] | None:
    which = next((w for rx, w in _NIGHTS if rx.search(text)), None)
    if which is None:
        return None
    during = now.hour >= NIGHT_START or now.hour < NIGHT_END
    last = now.replace(hour=NIGHT_START, minute=0, second=0, microsecond=0)
    if now.hour < NIGHT_START:
        last -= timedelta(days=1)
    if which == -1:
        start = last - timedelta(days=1) if during else last
    elif which == 1:
        start = last + timedelta(days=1 if during else 2)
    else:
        start = last if during or past else last + timedelta(days=1)
    return start, start + timedelta(hours=24 - NIGHT_START + NIGHT_END)


def _readings(value: dict) -> list[tuple[datetime, datetime]]:
    """Each reading of a time entity as a stretch (an instant spans its
    grain: "um 4" is 4:00-5:00)."""
    found = []
    for v in value.get("values") or [value]:
        if v.get("type") == "interval":
            start, end = v.get("from"), v.get("to")
            if start and end:
                found.append(
                    (datetime.fromisoformat(start["value"]), datetime.fromisoformat(end["value"]))
                )
        elif "value" in v:
            at = datetime.fromisoformat(v["value"])
            found.append((at, _span_end(at, v.get("grain") or value.get("grain", "day"))))
    return found


def _latest_begun(
    readings: list[tuple[datetime, datetime]], now: datetime
) -> tuple[datetime, datetime]:
    """The latest reading that has begun. Duckling's are all ahead ("um 4"
    at 14:00: 16:00, 4:00 tomorrow, …), so then the first one, stepped back
    by their interval until it has (4:00 today)."""
    readings = [(s.astimezone(now.tzinfo), e.astimezone(now.tzinfo)) for s, e in readings]
    begun = [r for r in readings if r[0] <= now]
    if begun:
        return max(begun)
    start, end = readings[0]
    if len(readings) > 1 and (step := readings[1][0] - start) > timedelta(0):
        while start > now:
            start, end = start - step, end - step
    return start, end


async def read_time(text: str, duckling: Ask, now: datetime, past: bool = False) -> Span:
    """When `text` says ("heute Morgen um 4", "am Wochenende", "heute
    Nacht"); about the `past`, the latest reading that has begun."""
    text = repair(text)
    if night := _night(text, now, past):
        return Span(night[0], night[1], "night")
    entities = _times(await duckling(text, LOCALE, ["time"]))
    if not entities:
        return Span(reason="no time")
    value = entities[0]["value"]
    readings = _readings(value)
    if not readings:
        return Span(reason="vague time")
    start, end = _latest_begun(readings, now) if past else readings[0]
    grain = "interval" if value.get("type") == "interval" else value.get("grain", "day")
    return Span(start, end, grain)
