"""A real Home Assistant core per test, with this integration as a custom
component, and a real Duckling (`duckling-example-exe` from PATH)."""

import shutil
import socket
import subprocess
import time
from pathlib import Path

import aiohttp
import pytest
from homeassistant import loader
from homeassistant.bootstrap import async_load_base_functionality
from homeassistant.config_entries import ConfigEntries
from homeassistant.core import HomeAssistant
from homeassistant.helpers import aiohttp_client
from homeassistant.setup import async_setup_component

PKG_DIR = Path(__file__).resolve().parent.parent / "custom_components" / "duckling"


@pytest.fixture
async def hass(tmp_path):
    custom = tmp_path / "custom_components"
    custom.mkdir()
    (custom / "duckling").symlink_to(PKG_DIR)
    hass = HomeAssistant(str(tmp_path))
    hass.config.skip_pip = True
    hass.config.language = "de"
    await hass.config.async_set_time_zone("Europe/Berlin")
    loader.async_setup(hass)
    hass.config_entries = ConfigEntries(hass, {})
    assert await async_load_base_functionality(hass)
    assert await async_setup_component(hass, "homeassistant", {})
    yield hass
    await hass.async_stop(force=True)


class _PlainResolver(aiohttp.ThreadedResolver):
    """Home Assistant's resolver also asks mDNS, which build sandboxes lack."""

    async def real_close(self) -> None:
        await self.close()


@pytest.fixture(autouse=True)
def plain_resolver(monkeypatch):
    monkeypatch.setattr(aiohttp_client, "_async_make_resolver", lambda hass: _PlainResolver())


@pytest.fixture
def duckling_url(tmp_path):
    if not shutil.which("duckling-example-exe"):
        pytest.skip("no duckling-example-exe")
    with socket.socket() as sock:
        sock.bind(("127.0.0.1", 0))
        port = sock.getsockname()[1]
    workdir = tmp_path / "duckling"
    workdir.mkdir()
    process = subprocess.Popen(
        ["duckling-example-exe", "--address", "127.0.0.1", "--port", str(port)],
        cwd=workdir,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
    )
    for _ in range(200):
        assert process.poll() is None, "duckling exited"
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.1):
                break
        except OSError:
            time.sleep(0.05)
    yield f"http://127.0.0.1:{port}"
    process.terminate()
    process.wait()


async def setup(hass: HomeAssistant, url: str) -> None:
    assert await async_setup_component(hass, "duckling", {"duckling": {"url": url}})
    await hass.async_block_till_done()
