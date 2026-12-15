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
            description = "Satellite device names (as the satellite announces itself) whose TTS output should be redirected; the entity is assist_satellite.<slug>";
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
          convertToWav = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Convert FLAC replies (Voice PE) to WAV for the Sonos, which can't play FLAC";
          };
          requestWav = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Ask Home Assistant for WAV replies where a satellite names no format, so it has no MP3 to encode";
          };
          liveDuck = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Experimental, needs the duck (on by default): stream the duck clip to the Sonos from the wake word on and play the reply into that stream";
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
      // lib.optionalAttrs r.convertToWav { convert_to_wav = true; }
      // lib.optionalAttrs r.requestWav { request_wav = true; }
      // lib.optionalAttrs r.liveDuck { live_duck = true; }
    ) cfg;

    services.home-assistant.config.tts_relay.sounds = config.hass.voice.soundUrls;
  };
}
