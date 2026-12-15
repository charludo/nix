{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.hass.voice) sounds;
  every = sound: (lib.ha.soundDurationMs pkgs sound - lib.ha.voice.playbackStartMs) / 1000.0 + 3;
  workAnnounce = {
    patterns = [ ".*" ];
    properties."X-MICROSOFT-CDO-BUSYSTATUS" = "^BUSY$";
    quiet.properties."X-MICROSOFT-CDO-BUSYSTATUS" = "^OOF$";
    areas = [ "wohnzimmer" ];
  };
in
{
  imports = [ ./ring.nix ];

  hass.remembrance = {
    enable = true;
    settings = {
      calendar = {
        url = "!secret remembrance_caldav_url";
        username = "!secret remembrance_caldav_username";
        password = "!secret remembrance_caldav_password";
        # Read by the ring script only; stripped from the YAML.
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
          label = "Charlotte Meeting";
          alerts = [ 300 ];
          announce = workAnnounce;
        }
        {
          name = "Arbeit Marie";
          url = "!secret remembrance_work_marie_ics";
          type = "feed";
          label = "Marie Meeting";
          alerts = [ 300 ];
          announce = workAnnounce;
        }
      ];
      ring = {
        timer = {
          interval = every sounds.timer;
          limit = 120;
        };
        # One round, said twice: "stopp" within the limit skips the repeat.
        reminder = {
          interval = 60;
          limit = 30;
        };
        alarm = {
          interval = every sounds.alarmclock;
          limit = 600;
        };
      };
      snooze_delay = 600;
    };
  };
}
