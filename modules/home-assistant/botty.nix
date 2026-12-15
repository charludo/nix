{ lib, config, ... }:
let
  cfg = config.hass.botty;
  e = config.hass.entities;

  zoneBool = slug: e.input_boolean.${"botty_${slug}_reinigen"};
  zoneToggles = lib.mapAttrsToList (slug: _: zoneBool slug) cfg.zones;

  vacuumCmd = data: {
    action = "vacuum.send_command";
    inherit data;
    target.entity_id = e.vacuum.botty;
  };

  maxRepeats = 3;

  repeats = "{{ states.input_number.botty_wiederholungen.state | int }}";
  coords =
    z:
    lib.concatMapStringsSep "," toString [
      z.x1
      z.y1
      z.x2
      z.y2
    ];
  zoneParam =
    slug: z: "{% if is_state('${zoneBool slug}', 'on') %}[${coords z},${repeats}],{% endif %}";
  zonedCleanParams = "[" + lib.concatStrings (lib.mapAttrsToList zoneParam cfg.zones) + "]";
in
{
  options.hass.botty = {
    zones = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }:
          {
            options = {
              name = lib.mkOption {
                type = lib.types.str;
                description = "Room name as spoken and shown";
              };
              id = lib.mkOption {
                type = lib.types.str;
                readOnly = true;
                default = lib.replaceStrings [ "ä" "ö" "ü" ] [ "ae" "oe" "ue" ] (lib.toLower config.name);
                defaultText = lib.literalMD "`name` lowercased, with ä/ö/ü as ae/oe/ue";
                description = "Name without umlauts, for intent names and scheduled action ids";
              };
              said = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                description = "How the room is said in \"Lass Botty … <said> reinigen\"";
              };
              x1 = lib.mkOption {
                type = lib.types.int;
                description = "First-corner X coordinate (vacuum map space)";
              };
              y1 = lib.mkOption {
                type = lib.types.int;
                description = "First-corner Y coordinate (vacuum map space)";
              };
              x2 = lib.mkOption {
                type = lib.types.int;
                description = "Opposite-corner X coordinate";
              };
              y2 = lib.mkOption {
                type = lib.types.int;
                description = "Opposite-corner Y coordinate";
              };
            };
          }
        )
      );
      default = { };
      description = "Vacuum zone rectangles";
    };

    rooms = lib.mkOption {
      type = lib.types.listOf lib.types.int;
      default = [ ];
      description = "Vacuum segment IDs";
    };

    vacuumCmd = lib.mkOption {
      type = lib.types.functionTo (lib.types.attrsOf lib.types.anything);
      readOnly = true;
      description = "Step that sends a command to the vacuum, given its data";
    };

    cleanRoom = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf lib.types.anything);
      readOnly = true;
      description = "Steps that clean only the zone of that name";
    };
  };

  config = lib.mkMerge [
    {
      hass.botty.vacuumCmd = vacuumCmd;

      hass.botty.cleanRoom = lib.mapAttrs (slug: _: [
        {
          action = "input_boolean.turn_off";
          target.entity_id = zoneToggles;
        }
        {
          action = "input_boolean.turn_on";
          target.entity_id = zoneBool slug;
        }
        { action = e.script.botty_reinigung; }
      ]) cfg.zones;
    }
    (lib.mkIf (cfg.zones != { }) {
      hass.devices.input_booleans = lib.mapAttrs' (
        slug: z:
        lib.nameValuePair "botty_${slug}_reinigen" {
          name = "Botty: ${z.name} reinigen";
          area = config.hass.areaNames.wohnzimmer;
        }
      ) cfg.zones;

      hass.devices.input_numbers = {
        botty_wiederholungen = {
          name = "Botty: Wiederholungen";
          min = 1;
          max = maxRepeats;
          step = 1;
          initial = 1;
          area = config.hass.areaNames.wohnzimmer;
        };
      };

      hass.scheduledActions = lib.mapAttrs' (
        slug: z:
        lib.nameValuePair z.id {
          name = "${z.name} reinigen";
          inherit (z) said;
          steps = cfg.cleanRoom.${slug};
        }
      ) cfg.zones;

      hass.scripts.botty_wiederholungen = {
        alias = "Botty Wiederholungen";
        icon = "mdi:repeat";
        sequence = [
          {
            "if" = [
              {
                condition = "numeric_state";
                entity_id = e.input_number.botty_wiederholungen;
                below = maxRepeats;
              }
            ];
            "then" = [
              {
                action = "input_number.increment";
                target.entity_id = e.input_number.botty_wiederholungen;
              }
            ];
            "else" = [
              {
                action = "input_number.set_value";
                data.value = 1;
                target.entity_id = e.input_number.botty_wiederholungen;
              }
            ];
          }
        ];
      };

      hass.scripts.botty_reinigung = {
        alias = "Botty Reinigung";
        icon = "mdi:robot-vacuum";
        sequence = [
          {
            "if" = [
              {
                condition = "and";
                conditions = map (entity_id: {
                  condition = "state";
                  inherit entity_id;
                  state = "off";
                }) zoneToggles;
              }
            ];
            "then" = [
              (vacuumCmd {
                command = "app_segment_clean";
                params = [ { segments = cfg.rooms; } ];
              })
            ];
            "else" = [
              (vacuumCmd {
                command = "app_zoned_clean";
                params = zonedCleanParams;
              })
            ];
          }
          {
            action = "input_boolean.turn_off";
            target.entity_id = zoneToggles;
          }
          {
            action = "input_number.set_value";
            data.value = 1;
            target.entity_id = e.input_number.botty_wiederholungen;
          }
        ];
      };
    })
  ];
}
