"""Duckling for Home Assistant: what a Duckling server reads in text, as
services for scripts and intents.

`parse` returns Duckling's entities as they are; `time` reads when a question
is about ("heute Morgen um 4", "am Wochenende", "heute Nacht") as a stretch
of time, with what Duckling gets wrong in the language fixed.
"""

from __future__ import annotations

from typing import Any

import voluptuous as vol
from homeassistant.core import HomeAssistant, ServiceCall, ServiceResponse, SupportsResponse
from homeassistant.helpers import config_validation as cv
from homeassistant.helpers.aiohttp_client import async_get_clientsession
from homeassistant.helpers.typing import ConfigType
from homeassistant.util import dt as dt_util

from .client import DucklingError, client
from .times import reader_for

DOMAIN = "duckling"
CONF_URL = "url"

CONFIG_SCHEMA = vol.Schema(
    {DOMAIN: vol.Schema({vol.Required(CONF_URL): cv.url})}, extra=vol.ALLOW_EXTRA
)

# Duckling's locales are language_REGION; a bare language gets its main region.
_REGIONS = {"de": "DE", "en": "US", "es": "ES", "fr": "FR", "it": "IT", "nl": "NL", "pt": "BR"}


def locale_for(language: str) -> str:
    lang, _, region = language.replace("-", "_").partition("_")
    region = region or _REGIONS.get(lang.lower(), lang)
    return f"{lang.lower()}_{region.upper()}"


SERVICES: dict[str, vol.Schema] = {
    "parse": vol.Schema(
        {
            vol.Required("text"): cv.string,
            vol.Optional("dims", default=["time"]): vol.All(cv.ensure_list, [cv.string]),
            vol.Optional("language"): cv.string,
        }
    ),
    "time": vol.Schema(
        {
            vol.Required("text"): cv.string,
            vol.Optional("past", default=False): cv.boolean,
            vol.Optional("language"): cv.string,
        }
    ),
}


async def async_setup(hass: HomeAssistant, config: ConfigType) -> bool:
    if DOMAIN not in config:
        return True
    url = config[DOMAIN][CONF_URL]

    async def handle(call: ServiceCall) -> ServiceResponse:
        d = call.data
        language = d.get("language") or hass.config.language
        now = dt_util.now()
        ask = client(async_get_clientsession(hass), url, hass.config.time_zone, now)
        response: dict[str, Any]
        try:
            if call.service == "parse":
                entities = await ask(d["text"], locale_for(language), d["dims"])
                response = {"status": "ok", "entities": entities}
            elif (read := reader_for(language)) is None:
                response = {"status": "invalid", "reason": f"no reader for {language}"}
            else:
                span = await read(d["text"], ask, now, d["past"])
                response = (
                    {"status": "invalid", "reason": span.reason}
                    if span.reason or span.start is None or span.end is None
                    else {
                        "status": "ok",
                        "from": span.start.isoformat(),
                        "to": span.end.isoformat(),
                        "grain": span.grain,
                    }
                )
        except DucklingError as err:
            response = {"status": "invalid", "reason": f"duckling: {err}"}
        return response

    for name, schema in SERVICES.items():
        hass.services.async_register(
            DOMAIN, name, handle, schema=schema, supports_response=SupportsResponse.ONLY
        )
    return True
