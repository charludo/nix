{ config, lib, ... }:
let
  silent = lib.ha.voice.silentAction;
  unmute = lib.ha.voice.unmuteSatellite { inherit config; };

  speakerIntent =
    {
      muted,
      words,
      text,
    }:
    speaker:
    silent {
      sentences = [
        "(Lautsprecher|Sonos) im ${speaker.name} ${words}"
        "${speaker.name} (Lautsprecher|Sonos) ${words}"
      ];
      script = {
        action = lib.ha.voice.muteAction speaker.sonos muted;
        speech.text = text;
      };
    };

  muteIntent = speakerIntent {
    muted = true;
    words = "(stumm|aus)";
    text = "Stummgeschaltet.";
  };
  unmuteIntent = speakerIntent {
    muted = false;
    words = "(an|laut)";
    text = "Wieder laut.";
  };

  setVolume = computeVolume: [
    {
      "if" = [
        {
          condition = "template";
          value_template = lib.ha.voice.hasSatelliteTarget;
        }
      ];
      "then" = [
        {
          action = "media_player.volume_set";
          target.entity_id = lib.ha.voice.satelliteTarget;
          data.volume_level = computeVolume;
        }
      ];
    }
  ];

  relativeVolume = op: ''
    {%- set t = area_to_target[preferred_area_id] -%}
    {%- set cur = (state_attr(t, 'volume_level') or 0.5) | float -%}
    {{ ${op} }}
  '';
in
{
  hass.voice.intents =
    lib.mergeAttrsList (
      map (speaker: {
        "Lautsprecher${lib.ha.mkTitleSlug speaker.name}Aus" = muteIntent speaker;
        "Lautsprecher${lib.ha.mkTitleSlug speaker.name}An" = unmuteIntent speaker;
      }) config.hass.speakers
    )
    // {
      MusikLautstaerke = silent (unmute {
        sentences = [ "Lautstärke {level}" ];
        # STT writes the numbers out, and closest_intent only knows a range's digits.
        lists.level.values = lib.concatLists (
          lib.imap1
            (n: word: [
              {
                "in" = word;
                out = n;
              }
              {
                "in" = toString n;
                out = n;
              }
            ])
            [
              "eins"
              "zwei"
              "drei"
              "vier"
              "fünf"
              "sechs"
              "sieben"
              "acht"
              "neun"
              "zehn"
            ]
        );
        script.action = setVolume "{{ (level | int) / 10 }}";
      });

      MusikLauter = silent (unmute {
        sentences = [
          "Lauter"
          "Lautstärke (hoch|höher|hoeher)"
        ];
        script.action = setVolume (relativeVolume "[1.0, cur + 0.05] | min");
      });

      MusikLeiser = silent (unmute {
        sentences = [
          "Leiser"
          "Lautstärke (runter|niedriger)"
        ];
        script.action = setVolume (relativeVolume "[0.0, cur - 0.05] | max");
      });
    };
}
