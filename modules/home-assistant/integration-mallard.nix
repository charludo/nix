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
  imports = [ inputs.mallard.nixosModules.default ];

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
    # hass-mallard sends Music Assistant's library; mallard keeps it for the sync.
    services.mallard = {
      enable = true;
      host = "127.0.0.1";
      inherit (cfg) port;
      enrichment.enable = true;
      sync = {
        enable = true;
        # Albums MusicBrainz has no release for (Swan Lake) get placed track by track.
        perTrackFallback = true;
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
        # mallard's classical defaults name the catalogue, ensemble and conductor; here they don't.
        options = {
          catalog = false;
          ensembles = false;
          conductor = false;
        };
        localization = {
          works = [
            "de"
            "romanised"
          ];
          titles = [
            "de"
            "romanised"
          ];
          artists = [
            "de"
            "en"
            "romanised"
          ];
        };
      }
    ];
  };
}
