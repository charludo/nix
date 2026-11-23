from datetime import timedelta

DOMAIN = "echo_wall_clock"

CONF_ADDRESS = "address"
CONF_ADAPTER = "adapter"
CONF_RING_FOR = "ring_for"

DEFAULT_RING_FOR = 600

CONF_MIRROR_TIMERS = "mirror_timers"
CONF_MIRROR_VOICE_TIMERS = "mirror_voice_timers"
DEFAULT_MIRROR_TIMERS = True
DEFAULT_MIRROR_VOICE_TIMERS = True

# As the services and entities name them; the wire uses upper case.
KIND_TIMER = "timer"
KIND_ALARM = "alarm"
KIND_REMINDER = "reminder"
KINDS = (KIND_TIMER, KIND_ALARM, KIND_REMINDER)

ATTR_ALERT_ID = "alert_id"
ATTR_ALERTS = "alerts"
ATTR_AT = "at"
ATTR_DEVICE_ID = "device_id"
ATTR_DURATION = "duration"
ATTR_EXTEND = "extend"
ATTR_KIND = "kind"
ATTR_LABEL = "label"

EVENT_ALERT_DUE = f"{DOMAIN}_alert_due"
EVENT_ALERT_ENDED = f"{DOMAIN}_alert_ended"

# A safety net in case BlueZ's "connected" signal is missed.
POLL_INTERVAL = timedelta(seconds=30)
SCAN_SECONDS = 20

STORAGE_VERSION = 1
SHARED_LOCK = f"{DOMAIN}_lock"
