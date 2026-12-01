{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.hass.duckling;
in
{
  options.hass.duckling.enable = lib.mkEnableOption "Duckling on this host, and hass-duckling's `duckling.parse` / `duckling.time` services";

  config = lib.mkIf cfg.enable {
    services.duckling.enable = true;
    systemd.services.duckling.before = [ "home-assistant.service" ];

    services.home-assistant.customComponents = [ pkgs.ours.hass-duckling ];
    services.home-assistant.config.duckling.url = config.services.duckling.url;
  };
}
