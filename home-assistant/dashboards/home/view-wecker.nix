{ lib, calendars }:
# Timers, alarms and reminders (remembrance). Edit alarms and reminders in
# the calendar or by voice.
let
  inherit (lib) ha;
  cards = import ./remembrance-cards.nix { inherit lib; };
  nextAlarm = "sensor.remembrance_next_alarm";
in
{
  type = "sections";
  max_columns = 1;
  path = "wecker";
  icon = "mdi:alarm";
  header.card = ha.mkBadgeTitleCard {
    name = "Wecker";
    badgeCard = ha.mkHeaderBadge {
      entity = nextAlarm;
      name = ''[[[ const s = states["${nextAlarm}"]; if (!s || !s.attributes.next_ring) return "Kein Wecker"; return new Date(s.state).toLocaleString("de-DE", { weekday: "short", hour: "2-digit", minute: "2-digit" }); ]]]'';
    };
  };
  sections = [
    {
      type = "grid";
      cards = ha.mkButtonGrid 4 cards.timerQuickStart ++ [ cards.timerControls ];
    }
    {
      type = "grid";
      cards = [
        cards.alarmSwitches
        (cards.upcoming calendars)
      ];
    }
  ];
}
