{ config, ... }:
let
  a = config.hass.areaNames;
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
