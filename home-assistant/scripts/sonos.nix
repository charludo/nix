{ config, lib, ... }:
let
  e = config.hass.entities;

  mkVolumeToggle = name: entity: {
    alias = "Sonos ${name} toggle";
    icon = "mdi:volume-off";
    sequence = [
      {
        action = "media_player.volume_mute";
        target.entity_id = entity;
        data.is_volume_muted = "{{ not state_attr('${entity}', 'is_volume_muted') }}";
      }
    ];
  };

  toggles = lib.listToAttrs (
    map (
      speaker:
      lib.nameValuePair "sonos_${lib.ha.mkSlug speaker.name}_toggle" (
        mkVolumeToggle speaker.name speaker.sonos
      )
    ) config.hass.speakers
  );
in
{
  hass.scripts = toggles // {
    sonos_play_pause = {
      alias = "Sonos play pause";
      icon = "mdi:music-note";
      sequence = [
        {
          action = "media_player.media_play_pause";
          target.entity_id = e.media_player.alle;
        }
      ];
    };

    sonos_reset = {
      alias = "Sonos reset";
      mode = "single";
      sequence = [
        {
          action = "media_player.media_stop";
          target.entity_id = [ e.media_player.alle ] ++ map (s: s.sonos) config.hass.speakers;
        }
        # Needs the MA group's "Power control" set to fake; without it
        # MA's universal group advertises no TURN_ON/TURN_OFF.
        {
          action = "media_player.turn_off";
          target.entity_id = e.media_player.alle;
        }
        { delay.seconds = 1; }
        {
          action = "media_player.turn_on";
          target.entity_id = e.media_player.alle;
        }
      ];
    };

    media_seek = {
      alias = "Media Seek";
      icon = "mdi:fast-forward-15";
      mode = "queued";
      sequence = [
        {
          condition = "template";
          value_template = "{{ (state_attr(media_player, 'media_position')) != none }}";
        }
        { variables.was_playing = "{{ states(media_player) in ['playing', 'buffering'] }}"; }
        # media_position only updates on a state change, so pause before reading it.
        {
          action = "media_player.media_pause";
          target.entity_id = "{{ media_player }}";
        }
        { delay.milliseconds = 500; }
        {
          action = "media_player.media_seek";
          target.entity_id = "{{ media_player }}";
          data.seek_position = ''{{ state_attr(media_player, "media_position")|int + seek_amount }}'';
        }
        {
          "if" = "{{ was_playing }}";
          "then" = [
            {
              action = "media_player.media_play";
              target.entity_id = "{{ media_player }}";
            }
          ];
        }
      ];
    };
  };
}
