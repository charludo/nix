<div align="center">
  <img src="https://raw.githubusercontent.com/charludo/hass-echo-wall-clock/refs/heads/main/custom_components/echo_wall_clock/brand/logo.png" alt="hass-echo-wall-clock" height="512px"/>
  <h1>hass-echo-wall-clock</h1>
</div>

<p align="center">
	Use an Echo Wall Clock with Home Assistant instead of an Echo.<br/>Timers on the wall, no Echo needed.
</p>

<p align="center">
	<a href="https://github.com/charludo/hass-echo-wall-clock/stargazers">
		<img alt="Stars" src="https://img.shields.io/github/stars/charludo/hass-echo-wall-clock?style=for-the-badge&logo=starship&color=F3B562&logoColor=D9E0EE&labelColor=302D41"></a>
	<a href="https://github.com/charludo/hass-echo-wall-clock/issues">
		<img alt="Issues" src="https://img.shields.io/github/issues/charludo/hass-echo-wall-clock?style=for-the-badge&logo=bilibili&color=F06060&logoColor=D9E0EE&labelColor=302D41"></a>
	<a href="https://github.com/charludo/hass-echo-wall-clock">
		<img alt="Tests" src="https://img.shields.io/github/actions/workflow/status/charludo/hass-echo-wall-clock/nix.yml?color=8CBEB2&label=TESTS&logo=githubactions&style=for-the-badge&logoColor=D9E0EE&labelColor=302D41"/></a>
</p>

&#160;

### 🌲 Problem statement and solution

The Echo Wall Clock shows the timers, alarms and reminders of the Echo it is paired with, on an LED
ring around its face. Without an Echo, it is just a clock.

With this custom integration, Home Assistant takes the Echo's place: it keeps the clock connected,
sets its time, and puts timers, alarms and reminders on its LED ring. No Amazon account, cloud or
Echo involved.

Timers you already use show up by themselves: timer helpers and timers set by voice through Assist
(see [Timers from elsewhere](#-timers-from-elsewhere)). Anything else (alarms, reminders, another
timer integration) goes through the [actions](#-actions) and [events](#-entities-and-events) below.

Status: early. Pairing, time, and timers work on a real clock. How the clock shows alarms,
reminders, several timers at once and the notification indicator is still to be checked.

&#160;

### 📋 Requirements

- **Classic Bluetooth, through BlueZ.** The clock isn't Bluetooth LE, so Home Assistant's own
  Bluetooth stack and ESPHome proxies can't reach it. The integration talks to BlueZ over the
  system D-Bus (HA OS and most installs have this) and needs a Python built with Bluetooth sockets.
- **`CAP_NET_RAW` for Home Assistant**, which HA OS and most installs give it for its own Bluetooth
  stack. The integration needs it to put the idle link into power saving mode; without it, the
  setup dialog warns you, and the clock's batteries last about a week instead of months.
- **An adapter within range of the clock.** Classic Bluetooth, a few metres through walls.
- **The clock away from its Echo.** Remove it in the Alexa app or switch the Echo off, or the two
  compete for it.

#### By installation type

- **Home Assistant OS**: works as is.
- **Container (Docker, Podman)**: run with `--network=host` (the kernel only allows Bluetooth
  sockets in the host's network namespace) and mount the host's D-Bus with
  `-v /run/dbus:/run/dbus:ro`, as for Home Assistant's own Bluetooth. The host needs BlueZ
  running. `NET_RAW` is among Docker's default capabilities; if you drop capabilities, keep it.
- **Core (Python venv)**: the host's BlueZ and D-Bus are used directly. Give the Home Assistant
  process `CAP_NET_RAW` (for example `AmbientCapabilities=CAP_NET_RAW` in its systemd unit), or
  live with the shorter battery life.
- **macOS, Windows**: not supported; BlueZ is Linux only.

&#160;

### 📦 Installation

#### Via HACS, custom repository

1. Open HACS, click the three-dot menu (top right) -> **Custom repositories**.
1. Paste `https://github.com/charludo/hass-echo-wall-clock`, set **Type** to *Integration*, click
   **Add**.
1. Find **Echo Wall Clock** in the HACS list, click **Download**.
1. Restart Home Assistant.
1. Add the integration (see below).

#### Manually

Copy `custom_components/echo_wall_clock` into your config's `custom_components` folder and restart.

&#160;

### ⚙️ Configuration

**Settings** -> **Devices & services** -> **Add integration** -> **Echo Wall Clock**. A clock the
adapter has already paired with is offered directly; otherwise put the clock into pairing mode and
Home Assistant looks for it for 20 seconds, pairs and adds it. Nothing to type. With several
powered adapters you choose one first.

| Option | Default | Meaning |
| --- | --- | --- |
| **Ring for** | 10 minutes | How long a due alert is left ringing before it's cancelled for you. |
| **Show timer helpers** | on | Running `timer.*` helpers appear on the clock. |
| **Show voice timers** | on | Timers set by voice through Assist appear on the clock. |

&#160;

### ⏱️ Timers from elsewhere

- **Timer helpers** (`timer.*`): a running one is a timer on the clock until it finishes. Pausing or
  cancelling it takes it off, resuming puts it back.
- **Voice timers** ("set a timer for 5 minutes" through Assist): the same, including adding or
  removing time. Home Assistant only tells the satellite about these, so the integration listens in
  on Home Assistant's internal timer handling. A Home Assistant update can break that; the
  satellites keep working either way, and the option turns it off.
- **Which ones**: if the clock's device has an area, only timers from that area (the helper's own
  area, or the satellite's) and timers without one; without an area, all of them.
- **When one finishes**, it's gone from Home Assistant at once, but the clock rings for **Ring for**
  like any due alert. `cancel_alert` stops it earlier.
- They're alerts like any other, with the IDs `timer:<entity id>` and `voice:<timer id>`. Alerts
  you set yourself are never touched.

&#160;

### 💡 How it works

While the clock misses its Echo it opens a Bluetooth link about once a minute and looks for a
Serial Port service on the other end. Home Assistant publishes one, and when the link comes up it
connects back, encrypted, to the clock's data channel, sends the time and every alert it should
show, and stays connected, sending the time again every half hour. If the clock goes away (new
batteries, out of range), it's brought up to date when it's back; alerts cancelled meanwhile are
deleted then.

Two seconds after the last message, the link is put into Bluetooth's sniff mode, as an Echo does:
the clock's radio then only wakes every half second instead of all the time. Anything sent to the
clock wakes the link first, so it reaches the clock up to half a second later. Alerts are stored,
so a Home Assistant restart loses nothing.

The messages are the Alexa Gadgets Toolkit's, byte for byte what an Echo sends. The clock reads
alert IDs as numbers, so it only ever gets 10-digit ones made up here; any other ID would collide
with every other alert (each new one replacing the last).

&#160;

### 🔍 Actions

All take an optional `device_id`, needed only with more than one clock. Those that set an alert
return it (`alert_id`, `kind`, `at`, `label`, `ringing`).

| Action | Fields | |
| --- | --- | --- |
| `set_timer` | `duration`, `alert_id`?, `label`? | A timer on the LED ring. |
| `set_alarm` | `at`, `alert_id`?, `label`? | `at`: a date and time, or a time of day (the next one). |
| `set_reminder` | `at`, `alert_id`?, `label`? | |
| `update_alert` | `alert_id`, one of `at`, `duration`, `extend` | Moves it; `extend` may be negative. Into the past cancels it. |
| `cancel_alert` | `alert_id` | Also stops a ringing alert. |
| `cancel_all` | `kind`? | |
| `list_alerts` | `kind`? | Returns `connected` and the alerts, soonest first. |
| `sync_time` | | |

`alert_id` is yours to choose (any text), so a caller can use its own IDs; setting an existing one
replaces it. Without one, the alert's ID is made up for you and returned. Either way the clock never
sees it: it gets a numeric ID of its own, which the response also shows as `token`. `label` stays
in Home Assistant: the clock has no display for it.

&#160;

### 🧭 Entities and events

Per clock:

- `binary_sensor.*_connected`: whether the clock is connected now.
- `sensor.*_next_timer`, `*_next_alarm`, `*_next_reminder`: when the next one is due (or was, while
  it rings), with all of that kind in the `alerts` attribute.
- `switch.*_notification_indicator`: what an Echo does for a new notification.
- `button.*_sync_time`.

Events, with the alert's fields plus `device_id` and `address`:

- `echo_wall_clock_alert_due`: an alert is due; the clock rings by itself.
- `echo_wall_clock_alert_ended`: a due alert ended; `reason` is `cancelled`, `timeout` (rang for
  **Ring for**) or `expired` (ran out while Home Assistant was down).

&#160;

### 🧪 Development

`nix develop` gives a shell with Home Assistant, dbus-fast, pytest and ruff; `nix flake check` runs
both test suites, the linter and the formatter check.

- `tests/`: the protocol (checked against bytes a real Echo sent) and the clock's sessions, against
  a stand-in clock. No Home Assistant.
- `tests_ha/`: setup, actions, entities and events on a real Home Assistant core, with BlueZ
  simulated.

```sh
pytest tests
cd tests_ha && pytest -o asyncio_mode=auto -o filterwarnings= .
```

&#160;

Echo and Alexa are trademarks of Amazon. This project isn't affiliated with or endorsed by Amazon.

<a href="https://www.buymeacoffee.com/charludo" target="_blank"><img src="https://cdn.buymeacoffee.com/buttons/v2/default-violet.png" alt="Buy Me a Coffee" style="height: 60px !important;width: 217px !important;" ></a>

&#160;
