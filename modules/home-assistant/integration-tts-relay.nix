{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.hass.ttsRelay;
in
{
  options.hass.ttsRelay = lib.mkOption {
    default = [ ];
    description = "List of routes mapping `assist_satellite` entities to a target Sonos `media_player`";
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Route name, unique; its slug is the route's ID";
          };
          satellites = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            description = "assist_satellite entity_ids whose TTS output should be redirected";
          };
          target = lib.mkOption {
            type = lib.types.str;
            description = "Sonos media_player entity_id that plays the TTS response";
          };
          volume = lib.mkOption {
            type = lib.types.nullOr (lib.types.numbers.between 0.0 1.0);
            default = config.hass.voice.ttsVolume;
            defaultText = lib.literalExpression "config.hass.voice.ttsVolume";
            description = "TTS playback volume (0.0–1.0) only for the announcement, null for the speaker's own";
          };
          rules = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [
              "intent_sounds"
              "chime_on_success"
              "quiet_on_no_match"
              "chime_on_error"
              "chime_on_no_answer"
            ];
            description = "tts_relay reply rules (by ID) deciding what plays instead of the speech";
          };
        };
      }
    );
  };

  config = lib.mkIf (cfg != [ ]) {
    services.home-assistant.customComponents = [ pkgs.ours.hass-tts-relay ];

    services.home-assistant.config.tts_relay.routes = map (
      r:
      {
        inherit (r) name target rules;
        satellites = map (s: "assist_satellite.${lib.ha.mkSlug s}") r.satellites;
      }
      // lib.optionalAttrs (r.volume != null) { inherit (r) volume; }
    ) cfg;

    # Named sounds for the reply rules (`intent_sounds`, `chime_on_success`, `chime_on_error`, `chime_on_no_answer`).
    services.home-assistant.config.tts_relay.sounds = lib.mapAttrs (
      _: path: "/local/sounds/${baseNameOf path}"
    ) (lib.filterAttrs (_: v: v != null) config.hass.voice.sounds);

    services.home-assistant.config.logger.logs."custom_components.tts_relay" = "debug";
  };
}
