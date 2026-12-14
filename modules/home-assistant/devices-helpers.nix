{ lib, config, ... }:
let
  cfg = config.hass.devices;
in
{
  options.hass.devices = {
    input_booleans = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "Friendly name shown in the UI";
            };
            icon = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "MDI icon";
            };
            initial = lib.mkOption {
              type = lib.types.nullOr lib.types.bool;
              default = null;
              description = "Initial state on Home Assistant startup";
            };
            area = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "HA area this entity belongs to";
            };
          };
        }
      );
      default = { };
      description = "Declarative input_boolean helpers keyed by slug";
    };

    input_numbers = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            name = lib.mkOption {
              type = lib.types.str;
              description = "Friendly name shown in the UI";
            };
            min = lib.mkOption {
              type = lib.types.number;
              description = "Minimum allowed value";
            };
            max = lib.mkOption {
              type = lib.types.number;
              description = "Maximum allowed value";
            };
            step = lib.mkOption {
              type = lib.types.number;
              default = 1;
              description = "Slider step size";
            };
            initial = lib.mkOption {
              type = lib.types.nullOr lib.types.number;
              default = null;
              description = "Initial value on Home Assistant startup";
            };
            icon = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "MDI icon";
            };
            unit_of_measurement = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Unit shown next to the value";
            };
            area = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "HA area this entity belongs to";
            };
          };
        }
      );
      default = { };
      description = "Declarative input_number helpers keyed by slug";
    };
  };

  config.services.home-assistant.config = {
    input_boolean = lib.mapAttrs (_: v: removeAttrs v [ "area" ]) cfg.input_booleans;
    input_number = lib.mapAttrs (_: v: removeAttrs v [ "area" ]) cfg.input_numbers;
  };
}
