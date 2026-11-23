# In active mode the clock's radio listens every few milliseconds: its batteries
# lasted a week instead of months. An Echo asks for sniff mode; BlueZ has no
# setting for it, and the kernel only enters it after a debugfs idle timeout
# that is off by default. So the controller is asked directly, over a raw HCI
# socket (CAP_NET_RAW). The kernel wakes the link by itself before sending data.

from __future__ import annotations

import fcntl
import socket
import struct
from pathlib import Path

# How long the link has to be idle before asking, and the sniff interval
# (in 0.625 ms slots). The clock accepted anything from 0.5 to 5 s; data for
# it waits at most one interval.
IDLE_SECONDS = 2.0
SNIFF_SLOTS = 800  # 0.5 s

CAP_NET_RAW = 13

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
    name = adapter.rstrip("/").rsplit("/", 1)[-1]
    if not name.startswith("hci") or not name[3:].isdigit():
        raise ValueError(f"not a BlueZ adapter path: {adapter}")
    return int(name[3:])


def conn_info_request(address: str) -> bytearray:
    bdaddr = bytes.fromhex(address.replace(":", ""))[::-1]
    return bytearray(bdaddr + bytes([ACL_LINK]) + bytes(_CONN_INFO_REQ_SIZE - 7 + _CONN_INFO_SIZE))


def conn_handle(reply: bytes, address: str) -> int:
    handle, bdaddr = struct.unpack_from("<H6s", reply, _CONN_INFO_REQ_SIZE)
    if bdaddr[::-1] != bytes.fromhex(address.replace(":", "")):
        raise OSError(f"no connection to {address}")
    return handle


def sniff_command(handle: int, slots: int = SNIFF_SLOTS) -> bytes:
    params = struct.pack("<HHHHH", handle, slots, slots, SNIFF_ATTEMPT, SNIFF_TIMEOUT)
    return struct.pack("<BHB", HCI_COMMAND_PKT, OP_SNIFF_MODE, len(params)) + params


def can_request_sniff(status: Path = Path("/proc/self/status")) -> bool:
    try:
        for line in status.read_text().splitlines():
            if line.startswith("CapEff:"):
                return bool(int(line.split()[1], 16) >> CAP_NET_RAW & 1)
    except (OSError, ValueError, IndexError):
        pass
    # Unknown: better no warning than a wrong one.
    return True


def request_sniff(adapter: str, address: str) -> None:
    with socket.socket(socket.AF_BLUETOOTH, socket.SOCK_RAW, socket.BTPROTO_HCI) as sock:
        sock.bind((adapter_index(adapter),))
        request = conn_info_request(address)
        fcntl.ioctl(sock, HCIGETCONNINFO, request)
        sock.send(sniff_command(conn_handle(request, address)))
