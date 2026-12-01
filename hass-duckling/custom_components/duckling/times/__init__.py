"""When a question is about ("heute Morgen um 4", "am Wochenende", "heute
Nacht"), as a stretch of time: one reader per language, on top of Duckling.
Duckling reads ahead ("um 4" at 14:00 is 16:00); asked about the past, a
reader takes the latest time meant that has begun (4:00 today)."""

from __future__ import annotations

from collections.abc import Awaitable, Callable
from dataclasses import dataclass
from datetime import datetime

from ..client import Ask


@dataclass
class Span:
    """From `start` until `end`, said as exactly as `grain` (Duckling's
    grain, "interval" or "night"); `reason` set: no time understood."""

    start: datetime | None = None
    end: datetime | None = None
    grain: str | None = None
    reason: str | None = None


# (text, Duckling, now, about the past) -> the stretch it says.
Reader = Callable[[str, Ask, datetime, bool], Awaitable[Span]]


def reader_for(language: str) -> Reader | None:
    """The reader for a language ("de", "de-DE", "de_CH"), if there is one."""
    from . import de

    readers: dict[str, Reader] = {"de": de.read_time}
    return readers.get(language.replace("_", "-").split("-")[0].lower())
