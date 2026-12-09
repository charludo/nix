{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.hass.voice) sounds;
  # Timers and alarms ring their chime with 3 s of quiet in between: a
  # round every chime + 3 s.
  every = sound: lib.ha.soundDurationMs pkgs sound / 1000.0 + 3;
  # Work feeds (Outlook): only accepted meetings, nothing while out of office.
  workAnnounce = {
    patterns = [ ".*" ];
    properties."X-MICROSOFT-CDO-BUSYSTATUS" = "^BUSY$";
    quiet.properties."X-MICROSOFT-CDO-BUSYSTATUS" = "^OOF$";
    areas = [ "wohnzimmer" ];
  };
in
{
  hass.remembrance = {
    enable = true;
    settings = {
      # Reminders and alarms live in this CalDAV calendar (Radicale on gsv).
      calendar = {
        url = "!secret remembrance_caldav_url";
        username = "!secret remembrance_caldav_username";
        password = "!secret remembrance_caldav_password";
        # The ring script says where (nix only, stripped from the YAML).
        readLocation = true;
      };
      calendars = [
        {
          name = "Privat Charlotte";
          url = "!secret remembrance_private_charlotte_url";
          username = "!secret remembrance_caldav_username";
          password = "!secret remembrance_caldav_password";
          readLocation = true;
          alerts = [ 300 ];
        }
        {
          name = "Arbeit Charlotte";
          url = "!secret remembrance_work_charlotte_ics";
          type = "feed";
          alerts = [ 300 ];
          announce = workAnnounce;
        }
        {
          name = "Arbeit Marie";
          url = "!secret remembrance_work_marie_ics";
          type = "feed";
          # Shared as busy/free only: the titles are the status, not the meeting.
          label = "Meeting Marie";
          alerts = [ 300 ];
          announce = workAnnounce;
        }
      ];
      # Seconds between rounds, and until it gives up.
      ring = {
        timer = {
          interval = every sounds.timer;
          limit = 120;
        };
        # One round, said twice by the ring script; "stopp" within the
        # 30 s skips the repeat, "noch mal" afterwards rings it again.
        reminder = {
          interval = 60;
          limit = 30;
        };
        # "Sanft" ones get louder with time (see the ring script); up to ten
        # minutes.
        alarm = {
          interval = every sounds.alarmclock;
          limit = 600;
        };
      };
      snooze_delay = 600;
    };
  };
}
