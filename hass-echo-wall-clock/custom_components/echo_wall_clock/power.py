"""Sniff mode for the clock's Bluetooth link.

The link to the clock stays up all the time, and in active mode the clock's
radio listens every few milliseconds: its batteries lasted a week instead of
months. In sniff mode it only wakes at agreed intervals. An Echo asks for
that; BlueZ has no setting for it, and Linux only does it by itself with an
idle timeout that is off by default (and lives in debugfs). So once the link
has been idle for a moment, this asks the controller for sniff mode directly:
the HCI "Sniff Mode" command for the clock's connection, over a raw HCI
socket. That needs CAP_NET_RAW, which Home Assistant has for its own
Bluetooth stack. Sending data brings the link back to active by itself (the
kernel does that before any RFCOMM data goes out).

No Home Assistant imports here.
"""

from __future__ import annotations

import fcntl
import socket
import struct

# How long the link has to be idle before asking, and the sniff interval
# (in 0.625 ms slots). The clock accepted anything from 0.5 to 5 s; data for
# it waits at most one interval.
IDLE_SECONDS = 2.0
SNIFF_SLOTS = 800  # 0.5 s

# <bluetooth/hci.h>
HCIGETCONNINFO = 0x800448D5  # _IOR('H', 213, int)
ACL_LINK = 1
HCI_COMMAND_PKT = 1
OP_SNIFF_MODE = (0x02 << 10) | 0x0003  # Link Policy: Sniff Mode
SNIFF_ATTEMPT = 4  # slots
SNIFF_TIMEOUT = 1  # slots

# struct hci_conn_info_req: bdaddr (6), type (1), padding (1), then one
# struct hci_conn_info: handle (2), bdaddr (6), type, out, state (2),
# link_mode (4).
_CONN_INFO_REQ_SIZE = 8
_CONN_INFO_SIZE = 16


def adapter_index(adapter: str) -> int:
    """`/org/bluez/hci0` -> 0."""
    name = adapter.rstrip("/").rsplit("/", 1)[-1]
    if not name.startswith("hci") or not name[3:].isdigit():
        raise ValueError(f"not a BlueZ adapter path: {adapter}")
    return int(name[3:])


def conn_info_request(address: str) -> bytearray:
    bdaddr = bytes.fromhex(address.replace(":", ""))[::-1]
    return bytearray(bdaddr + bytes([ACL_LINK]) + bytes(_CONN_INFO_REQ_SIZE - 7 + _CONN_INFO_SIZE))


def conn_handle(reply: bytes, address: str) -> int:
    """The connection handle from a HCIGETCONNINFO reply, checking that it
    is the clock's connection."""
    handle, bdaddr = struct.unpack_from("<H6s", reply, _CONN_INFO_REQ_SIZE)
    if bdaddr[::-1] != bytes.fromhex(address.replace(":", "")):
        raise OSError(f"no connection to {address}")
    return handle


def sniff_command(handle: int, slots: int = SNIFF_SLOTS) -> bytes:
    params = struct.pack("<HHHHH", handle, slots, slots, SNIFF_ATTEMPT, SNIFF_TIMEOUT)
    return struct.pack("<BHB", HCI_COMMAND_PKT, OP_SNIFF_MODE, len(params)) + params


def request_sniff(adapter: str, address: str) -> None:
    """Ask the adapter to put its link to `address` into sniff mode. The
    answer comes as an HCI event, which the kernel handles; a link already in
    sniff mode just gets a refusal. Raises OSError (PermissionError without
    CAP_NET_RAW)."""
    with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, socket.BTPROTO_HCI) as sock:
        sock.bind((adapter_index(adapter),))
        request = conn_info_request(address)
        fcntl.ioctl(sock, HCIGETCONNINFO, request)
        sock.send(sniff_command(conn_handle(request, address)))
