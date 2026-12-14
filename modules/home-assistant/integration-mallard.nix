{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.hass.mallard;

  hass-mallard = pkgs.buildHomeAssistantComponent {
    owner = "charludo";
    domain = "mallard";
    inherit ((lib.importJSON "${inputs.hass-mallard}/custom_components/mallard/manifest.json")) version;
    src = inputs.hass-mallard;
  };
in
{
  options.hass.mallard = {
    enable = lib.mkEnableOption "mallard, resolving spoken music requests to library tracks";

    port = lib.mkOption {
      type = lib.types.port;
      default = 8000;
      description = "Port mallard listens on (localhost only)";
    };

    url = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "http://127.0.0.1:${toString cfg.port}";
      description = "mallard's local base URL";
    };
  };

  config = lib.mkIf cfg.enable {
    services.mallard = {
      enable = true;
      host = "127.0.0.1";
      inherit (cfg) port;
      enrichment.enable = true;
      sync = {
        enable = true;
        # Albums MusicBrainz has no release for (Swan Lake) get placed track by track.
        perTrackFallback = true;
        sources = [
          "artists"
          "genres"
          "genre-names"
          "composer-names"
          "source-names"
          "series"
          "animethemes"
          "places"
          "listenbrainz"
          "lyrics"
        ];
        # Japanese too, for the anime's titles: mallard's default is only the languages it speaks.
        languages = [
          "de"
          "en"
          "ja"
          "mul"
        ];
      };
    };

    services.home-assistant.customComponents = [ hass-mallard ];
    services.home-assistant.config.mallard = [
      {
        inherit (cfg) url;
        language = "de";
        # true = say it, false = don't, null = mallard's default.
        options = {
          title = true;
          movement = true;
          movementTitle = true;
          set = false;
          key = null;
          catalog = false;
          source = true;
          composed = false;
          versions = null;
          original = true;
          album = null;
          artist = true;
          composers = null;
          lyricists = false;
          librettists = false;
          arrangers = false;
          conductor = false;
          ensembles = false;
          soloists = null;
          singers = null;
          members = false;
          featured = false;
          otherPerformers = false;
          roles = false;
          year = null;
          place = null;
          translated = true;
          romanised = true;
          shortNames = false;
          noAbbreviations = false;
          arabicNumerals = true;
        };
      }
    ];
  };
}
