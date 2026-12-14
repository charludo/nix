{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.hass;
in
{
  options.hass.areas = lib.mkOption {
    default = { };
    description = "HA areas, written declaratively to .storage/core.area_registry";
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          order = lib.mkOption {
            type = lib.types.int;
            default = 1000;
            description = "Sort order for sidebar and dashboard tabs (lower = first)";
          };
          icon = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "MDI icon for the area";
          };
          humidityEntity = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Entity ID for the area's humidity sensor";
          };
          temperatureEntity = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Entity ID for the area's temperature sensor";
          };
        };
      }
    );
  };

  options.hass.areaNames = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    readOnly = true;
    default = lib.mapAttrs' (name: _: lib.nameValuePair (lib.ha.mkSlug name) name) cfg.areas;
    defaultText = lib.literalExpression "mapAttrs' (name: _: nameValuePair (mkSlug name) name) config.hass.areas";
    description = "Area display name by area slug, for the `area` of devices";
  };

  config = lib.mkIf (cfg.areas != { }) {
    systemd.tmpfiles.rules = [
      (lib.ha.storageFileRule pkgs config.services.home-assistant.configDir {
        key = "core.area_registry";
        version = 1;
        minor_version = 8;
        data.areas =
          map
            (nv: {
              id = lib.ha.mkSlug nv.name;
              inherit (nv) name;
              icon = nv.value.icon;
              humidity_entity_id = nv.value.humidityEntity;
              temperature_entity_id = nv.value.temperatureEntity;
              aliases = [ ];
              floor_id = null;
              labels = [ ];
              picture = null;
              created_at = "1970-01-01T00:00:00+00:00";
              modified_at = "1970-01-01T00:00:00+00:00";
            })
            (lib.sort (a: b: a.value.order < b.value.order) (lib.mapAttrsToList lib.nameValuePair cfg.areas));
      })
    ];
  };
}
