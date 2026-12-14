{ lib, ... }:
{
  options.hass.devices.zigbee = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          id = lib.mkOption {
            type = lib.types.str;
            description = "Zigbee IEEE address, colon-separated (e.g. 00:15:8d:00:09:45:19:da)";
          };
          area = lib.mkOption {
            type = lib.types.str;
            description = "HA area this device belongs to";
          };
          binary_sensor = lib.ha.mkEntityListOption "Binary-sensor sub-entity names";
          diagnostic = lib.ha.mkEntityListOption "Diagnostic sub-entity names (battery, etc), emitted under the sensor domain";
          light = lib.ha.mkEntityListOption "Light sub-entity names";
          number = lib.ha.mkEntityListOption "Number sub-entity names";
          select = lib.ha.mkEntityListOption "Select sub-entity names";
          sensor = lib.ha.mkEntityListOption "Sensor sub-entity names";
          switch = lib.ha.mkEntityListOption "Switch sub-entity names";
        };
      }
    );
    default = { };
    description = "Zigbee devices managed by ZHA, keyed by human-readable name";
  };
}
