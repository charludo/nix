{ lib, ... }:
let
  entityList =
    description:
    lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      inherit description;
    };
in
{
  options.hass.devices.bluetooth = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          address = lib.mkOption {
            type = lib.types.strMatching "([0-9A-F]{2}:){5}[0-9A-F]{2}";
            description = "Bluetooth MAC address, upper-case and colon-separated";
          };
          integration = lib.mkOption {
            type = lib.types.str;
            description = "HA integration that owns the device; it is adopted through its config flow";
          };
          area = lib.mkOption {
            type = lib.types.str;
            description = "HA area this device belongs to";
          };
          binary_sensor = entityList "Binary-sensor sub-entity names";
          diagnostic = entityList "Diagnostic sub-entity names (battery, etc), emitted under the sensor domain";
          sensor = entityList "Sensor sub-entity names (translation_key or device_class)";
        };
      }
    );
    default = { };
    description = "Bluetooth devices adopted and named by the reconciler, keyed by human-readable name";
  };
}
