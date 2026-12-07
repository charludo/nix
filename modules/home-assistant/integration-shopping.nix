{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.hass.shopping;
in
{
  options.hass.shopping = {
    todoEntity = lib.mkOption {
      type = lib.types.str;
      default = "todo.einkaufsliste";
      description = "HA todo entity ID to read uncompleted items from";
    };

    stores = lib.mkOption {
      default = { };
      description = "Map of store display name to the sections shown on the shopping dashboard";
      example = lib.literalExpression ''
        {
          ALDI.sections = [ "Obst" "Gemüse" "Milchprodukte" ];
          REWE = {
            color = "red";
            sections = [ "Obst" "Aufschnitt" ];
          };
        }
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            sections = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              description = "Aisle-ordered list of section names";
            };
            color = lib.mkOption {
              type = lib.types.str;
              default = "green";
              description = "HA color name (red, green, ...) for the store's button and its stripe in the panel";
            };
            icon = lib.mkOption {
              type = lib.types.str;
              default = "mdi:cart-outline";
              description = "MDI icon shown on the store's button";
            };
          };
        }
      );
    };
  };

  config = lib.mkIf (cfg.stores != { }) {
    services.home-assistant.customComponents = [ pkgs.ours.hass-grocery-categorize ];

    services.home-assistant.config.grocery_categorize = {
      todo_entity = cfg.todoEntity;
      stores = lib.mapAttrsToList (name: store: {
        inherit name;
        inherit (store) icon color sections;
      }) cfg.stores;
    };
  };
}
