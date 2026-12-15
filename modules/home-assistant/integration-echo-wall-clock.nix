{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.hass.echoWallClock;
in
{
  options.hass.echoWallClock.enable = lib.mkEnableOption ''
    the Echo Wall Clock integration: Home Assistant stands in for the clock's
    Echo over Classic Bluetooth (BlueZ). Clocks are added in the UI
  '';

  config = lib.mkIf cfg.enable {
    services.home-assistant.customComponents = [ pkgs.ours.hass-echo-wall-clock ];

    hardware.bluetooth.enable = true;

    # Sniff mode (raw HCI socket) spares the clock's batteries; the module
    # allows only the Bluetooth sockets it knows of.
    systemd.services.home-assistant.serviceConfig.RestrictAddressFamilies = [ "AF_BLUETOOTH" ];
  };
}
