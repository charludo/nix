"""The services on a real Home Assistant core, with a real Duckling."""

from conftest import setup
from homeassistant.util import dt as dt_util


async def call(hass, service, **data):
    return await hass.services.async_call(
        "duckling", service, data, blocking=True, return_response=True
    )


async def test_parse(hass, duckling_url):
    await setup(hass, duckling_url)
    res = await call(hass, "parse", text="in 10 Minuten", dims=["duration"])
    assert res["status"] == "ok", res
    assert [e["value"]["normalized"]["value"] for e in res["entities"]] == [600]


async def test_time(hass, duckling_url):
    await setup(hass, duckling_url)
    now = dt_util.now()

    res = await call(hass, "time", text="heute Nacht", past=True)
    assert (res["status"], res["grain"]) == ("ok", "night"), res
    start = dt_util.parse_datetime(res["from"])
    assert (start.hour, start <= now) == (21, True)

    for past in (True, False):
        res = await call(hass, "time", text="um 4 Uhr", past=past)
        start = dt_util.parse_datetime(res["from"])
        assert (start.hour % 12, start <= now) == (4, past), res

    res = await call(hass, "time", text="irgendwann")
    assert res == {"status": "invalid", "reason": "no time"}
    res = await call(hass, "time", text="morgen", language="fr")
    assert res == {"status": "invalid", "reason": "no reader for fr"}


async def test_duckling_down(hass):
    await setup(hass, "http://127.0.0.1:9")
    res = await call(hass, "time", text="morgen")
    assert res["status"] == "invalid"
    assert res["reason"].startswith("duckling: ")
