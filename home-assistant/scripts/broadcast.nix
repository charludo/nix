{
  config,
  lib,
  pkgs,
  ...
}:
let
  e = config.hass.entities;

  reminderPath = config.hass.voice.sounds.reminder;
  reminderUrl = if reminderPath == null then null else "/local/sounds/${baseNameOf reminderPath}";
  reminderDurationMs = lib.ha.soundDurationMs pkgs reminderPath;

  speakers = [
    e.media_player.living_room
    e.media_player.office
  ];
  # As loud as the speech after it (tts_relay.speak): the route's volume, else ttsVolume.
  routeVolumes = lib.listToAttrs (
    map (r: lib.nameValuePair r.target r.volume) (lib.filter (r: r.volume != null) config.hass.ttsRelay)
  );

  playOnAll = mediaUrl: {
    repeat = {
      for_each = speakers;
      sequence = [
        {
          action = "media_player.play_media";
          target.entity_id = "{{ repeat.item }}";
          data = {
            announce = true;
            media_content_id = mediaUrl;
            media_content_type = "music";
            extra.volume = "{{ ((${builtins.toJSON routeVolumes}.get(repeat.item) or ${toString config.hass.voice.ttsVolume}) * 100) | round | int }}";
          };
        }
      ];
    };
  };
in
{
  hass.devices.input_booleans.broadcast_open = {
    name = "Broadcast form open";
    icon = "mdi:bullhorn";
  };

  services.home-assistant.config.input_text.broadcast_message = {
    name = "Broadcast";
    icon = "mdi:bullhorn";
    max = 200;
    initial = "";
  };

  hass.scripts.broadcast_announce = {
    alias = "Broadcast announce";
    icon = "mdi:bullhorn";
    mode = "queued";
    fields = {
      sender = {
        name = "Absender";
        selector.text = { };
      };
      message = {
        name = "Nachricht";
        required = true;
        selector.text.multiline = true;
      };
    };
    sequence =
      lib.optionals (reminderUrl != null) [
        (playOnAll reminderUrl)
        # The speech takes about 50 ms to start.
        { delay.milliseconds = reminderDurationMs - 50; }
      ]
      ++ [
        {
          action = "tts_relay.speak";
          data = {
            entity_id = speakers;
            message = "{{ (sender | default('Jemand', true)) ~ ' sagt: ' ~ message }}";
            volume = config.hass.voice.ttsVolume;
          };
        }
        {
          action = "input_text.set_value";
          target.entity_id = "input_text.broadcast_message";
          data.value = "";
        }
        {
          action = "input_boolean.turn_off";
          target.entity_id = e.input_boolean.broadcast_open;
        }
      ];
  };
}
