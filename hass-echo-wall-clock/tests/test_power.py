"""Sniff mode: the HCI command, and when the link asks for it."""

import asyncio
import logging
import socket

import pytest

from echo_wall_clock import bluez, power

CLOCK = "F8:54:B8:9B:20:E6"


def test_adapter_index():
    assert power.adapter_index("/org/bluez/hci0") == 0
    assert power.adapter_index("/org/bluez/hci12/") == 12
    with pytest.raises(ValueError):
        power.adapter_index("/org/bluez")


def test_sniff_command():
    # As btmon showed it going to the clock's connection (handle 512):
    # Sniff Mode (0x02|0x0003), max and min 500 ms, attempt 4, timeout 1.
    assert power.sniff_command(512).hex(" ") == "01 03 08 0a 00 02 20 03 20 03 04 00 01 00"


def test_conn_handle():
    request = power.conn_info_request(CLOCK)
    assert len(request) == 24
    assert request[:7].hex(":") == "e6:20:9b:b8:54:f8:01"
    # What the kernel writes back after the request: handle, then the address.
    request[8:16] = bytes.fromhex("0002") + bytes.fromhex("e6209bb854f8")
    assert power.conn_handle(request, CLOCK) == 512
    with pytest.raises(OSError):
        power.conn_handle(request, "00:11:22:33:44:55")


@pytest.fixture
def requests(monkeypatch):
    sent = []
    monkeypatch.setattr(power, "IDLE_SECONDS", 0.05)
    monkeypatch.setattr(power, "request_sniff", lambda adapter, address: sent.append(address))
    return sent


async def test_sniff_after_idle(requests):
    ours, theirs = socket.socketpair()
    ours.setblocking(False)
    link = bluez.RfcommLink(ours, CLOCK, "/org/bluez/hci0")
    try:
        await link.send(b"time")
        await asyncio.sleep(0.03)
        await link.send(b"alert")  # traffic restarts the wait
        await asyncio.sleep(0.03)
        assert requests == []
        await asyncio.sleep(0.05)
        assert requests == [CLOCK]

        theirs.send(b"reply")
        assert await link.recv() == b"reply"
        await asyncio.sleep(0.08)
        assert requests == [CLOCK, CLOCK]
    finally:
        link.close()
        theirs.close()


async def test_no_sniff_after_close(requests):
    ours, theirs = socket.socketpair()
    link = bluez.RfcommLink(ours, CLOCK, "/org/bluez/hci0")
    link.close()
    theirs.close()
    await asyncio.sleep(0.08)
    assert requests == []


async def test_without_adapter_nothing_is_asked(requests):
    ours, theirs = socket.socketpair()
    link = bluez.RfcommLink(ours)
    await asyncio.sleep(0.08)
    link.close()
    theirs.close()
    assert requests == []


async def test_missing_permission_warns_once(monkeypatch, caplog):
    def denied(adapter, address):
        raise PermissionError(1, "Operation not permitted")

    monkeypatch.setattr(power, "IDLE_SECONDS", 0.01)
    monkeypatch.setattr(power, "request_sniff", denied)
    monkeypatch.setattr(bluez, "_sniff_denied", False)
    links = []
    with caplog.at_level(logging.WARNING):
        for _ in range(2):
            ours, theirs = socket.socketpair()
            links.append((bluez.RfcommLink(ours, CLOCK, "/org/bluez/hci0"), theirs))
            await asyncio.sleep(0.03)
    for link, theirs in links:
        link.close()
        theirs.close()
    assert [r.message for r in caplog.records].count(caplog.records[0].message) == 1
    assert "CAP_NET_RAW" in caplog.records[0].message


@pytest.mark.parametrize(
    ("status", "expected"),
    [
        ("Name:\tpython3\nCapEff:\t000001ffffffffff\n", True),
        ("Name:\tpython3\nCapEff:\t0000000000000000\n", False),
        ("Name:\tpython3\nCapEff:\t0000000000002000\n", True),
        ("Name:\tpython3\n", True),
    ],
)
def test_can_request_sniff_reads_the_capability(tmp_path, status, expected):
    path = tmp_path / "status"
    path.write_text(status)
    assert power.can_request_sniff(path) is expected


def test_can_request_sniff_without_proc(tmp_path):
    assert power.can_request_sniff(tmp_path / "missing") is True
