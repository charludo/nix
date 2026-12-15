{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.hass.weatherRadar;

  # Hardcoded in the card, no config option.
  upstreamBaseUrl = "https://maps.dwd.de";
  wmsPath = "/geoserver/dwd/wms";

  redirected = cfg.wmsBaseUrl != upstreamBaseUrl;

  # The version is the only cache buster of lovelace module URLs.
  endpointSuffix = builtins.substring 0 8 (builtins.hashString "sha256" cfg.wmsBaseUrl);

  package = pkgs.home-assistant-custom-lovelace-modules.weather-radar-card.overrideAttrs (old: {
    __intentionallyOverridingVersion = true;
    version = old.version + lib.optionalString redirected "-${endpointSuffix}";

    postPatch =
      (old.postPatch or "")
      + lib.optionalString redirected ''
        grep -rlF "${upstreamBaseUrl}${wmsPath}" src \
          | xargs sed -i "s|${upstreamBaseUrl}${wmsPath}|${cfg.wmsBaseUrl}${wmsPath}|g"
      '';
  });
in
{
  options.hass.weatherRadar = {
    enable = lib.mkEnableOption "the weather-radar-card";

    wmsBaseUrl = lib.mkOption {
      type = lib.types.str;
      default = upstreamBaseUrl;
      example = "https://map-cache.paki.place";
      description = ''
        Scheme and host the card fetches DWD radar tiles from, without a path.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    services.home-assistant.customLovelaceModules = [ package ];
  };
}
