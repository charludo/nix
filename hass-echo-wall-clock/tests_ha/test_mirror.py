import socket
from datetime import timedelta

from conftest import until
from homeassistant.helpers import area_registry as ar
from homeassistant.helpers import device_registry as dr
from homeassistant.setup import async_setup_component
from homeassistant.util import dt as dt_util
from test_clock_ha import add_entry, call

PASTA = "timer:timer.pasta"


async def timers(hass) -> None:
    assert await async_setup_component(
        hass,
        "timer",
        {"timer": {"pasta": {"duration": "00:05:00"}, "tea": {"duration": "00:00:01"}}},
    )


async def voice(hass):
    from homeassistant.auth import auth_manager_from_config
    from homeassistant.components.intent.const import TIMER_DATA

    hass.auth = await auth_manager_from_config(hass, [], [])
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    http = {"http": {"server_host": "127.0.0.1", "server_port": port}}
    assert await async_setup_component(hass, "http", http)
    assert await async_setup_component(hass, "intent", {})
    return hass.data[TIMER_DATA]


async def timer_action(hass, action: str, entity_id: str = "timer.pasta") -> None:
    await hass.services.async_call("timer", action, {"entity_id": entity_id}, blocking=True)
    await hass.async_block_till_done()


def alerts(entry) -> dict:
    return entry.runtime_data.clock.state.alerts


def close_to(at, expected) -> bool:
    return abs(at - expected) < timedelta(seconds=3)


async def test_timer_helpers_appear_on_the_clock(hass, world):
    await timers(hass)
    entry = await add_entry(hass)

    await timer_action(hass, "start")
    alert = alerts(entry)[PASTA]
    assert (alert.kind, alert.label) == ("TIMER", "pasta")
    assert close_to(alert.at, dt_util.now() + timedelta(minutes=5))

    await timer_action(hass, "pause")
    assert PASTA not in alerts(entry)
    await timer_action(hass, "start")
    assert PASTA in alerts(entry)
    await timer_action(hass, "cancel")
    assert PASTA not in alerts(entry)


async def test_a_finished_timer_keeps_ringing(hass, world):
    await timers(hass)
    entry = await add_entry(hass)
    await timer_action(hass, "start", "timer.tea")
    assert "timer:timer.tea" in alerts(entry)
    await until(lambda: hass.states.get("timer.tea").state == "idle")
    await hass.async_block_till_done()
    assert "timer:timer.tea" in alerts(entry)


async def test_running_timers_are_picked_up_at_start(hass, world):
    await timers(hass)
    await timer_action(hass, "start")
    entry = await add_entry(hass)
    assert PASTA in alerts(entry)


async def test_voice_timers_appear_on_the_clock(hass, world):
    manager = await voice(hass)
    told = []
    manager.register_handler("satellite", lambda event, timer: told.append(event))
    entry = await add_entry(hass)

    timer_id = manager.start_timer("satellite", None, 5, None, "en", name="pasta")
    await hass.async_block_till_done()
    key = f"voice:{timer_id}"
    assert alerts(entry)[key].label == "pasta"
    assert close_to(alerts(entry)[key].at, dt_util.now() + timedelta(minutes=5))

    manager.add_time(timer_id, 60)
    await hass.async_block_till_done()
    assert close_to(alerts(entry)[key].at, dt_util.now() + timedelta(minutes=6))

    manager.pause_timer(timer_id)
    await hass.async_block_till_done()
    assert key not in alerts(entry)
    manager.unpause_timer(timer_id)
    await hass.async_block_till_done()
    assert key in alerts(entry)
    manager.cancel_timer(timer_id)
    await hass.async_block_till_done()
    assert key not in alerts(entry)

    assert told == ["started", "updated", "updated", "updated", "cancelled"]


async def test_only_timers_for_the_clocks_room(hass, world):
    manager = await voice(hass)
    entry = await add_entry(hass)
    areas = ar.async_get(hass)
    kitchen, office = areas.async_create("Kitchen"), areas.async_create("Office")
    devices = dr.async_get(hass)
    devices.async_update_device(entry.runtime_data.device_id, area_id=kitchen.id)
    satellites = {}
    for area in (kitchen, office):
        satellite = devices.async_get_or_create(
            config_entry_id=entry.entry_id, identifiers={("test", area.id)}
        )
        devices.async_update_device(satellite.id, area_id=area.id)
        manager.register_handler(satellite.id, lambda event, timer: None)
        satellites[area.id] = satellite.id

    here = manager.start_timer(satellites[kitchen.id], None, 5, None, "en")
    there = manager.start_timer(satellites[office.id], None, 5, None, "en")
    await hass.async_block_till_done()
    assert f"voice:{here}" in alerts(entry)
    assert f"voice:{there}" not in alerts(entry)


async def test_mirroring_can_be_turned_off(hass, world):
    await timers(hass)
    manager = await voice(hass)
    manager.register_handler("satellite", lambda event, timer: None)
    entry = await add_entry(hass, {"mirror_timers": False, "mirror_voice_timers": False})

    await timer_action(hass, "start")
    manager.start_timer("satellite", None, 5, None, "en")
    await hass.async_block_till_done()
    assert alerts(entry) == {}


async def test_stale_mirrored_alerts_go_and_others_stay(hass, world):
    entry = await add_entry(hass)
    await call(hass, "set_timer", duration={"minutes": 5}, alert_id="mine")
    await entry.runtime_data.clock.set_alert(
        "timer", dt_util.now() + timedelta(minutes=5), "voice:lost-in-a-restart"
    )

    await hass.config_entries.async_reload(entry.entry_id)
    await hass.async_block_till_done()
    assert list(alerts(entry)) == ["mine"]


async def test_options_switch_mirroring_live(hass, world):
    await timers(hass)
    entry = await add_entry(hass)
    result = await hass.config_entries.options.async_init(entry.entry_id)
    result = await hass.config_entries.options.async_configure(
        result["flow_id"], {"ring_for": 600, "mirror_timers": False, "mirror_voice_timers": True}
    )
    await hass.async_block_till_done()
    assert entry.options["mirror_timers"] is False

    await timer_action(hass, "start")
    assert PASTA not in alerts(entry)
