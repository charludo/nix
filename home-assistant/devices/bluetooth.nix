{ config, lib, ... }:
let
  a = lib.mapAttrs (_: v: v.name) config.hass.entities.area;
in
{
  hass.devices.bluetooth."Aranet4" = {
    address = "EC:3F:2E:79:63:F3";
    integration = "aranet";
    area = a.buro;
    sensor = [
      "carbon_dioxide"
      "humidity"
      "pressure"
      "temperature"
      "threshold"
    ];
    diagnostic = [ "battery" ];
  };
}
