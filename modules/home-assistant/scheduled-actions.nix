{ lib, config, ... }:
let
  cfg = config.hass.scheduledActions;
in
{
  options.hass.scheduledActions = lib.mkOption {
    default = { };
    description = ''
      What a reminder of the main calendar can do when it rings: its description
      has a line "Aktion: <name>" (see lib/ha-remembrance.nix)
    '';
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Name as announced and as kept in the calendar";
          };
          said = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            description = "How the room is said in \"Lass Botty … <said> reinigen\"";
          };
          steps = lib.mkOption {
            type = lib.types.listOf lib.types.anything;
            description = "Steps that run when the reminder rings";
          };
        };
      }
    );
  };

  # One automation per action: when items of the main calendar ring with its
  # "Aktion: <name>" line, run its steps and dismiss them.
  config.hass.automations = lib.mapAttrs' (
    id: action:
    lib.nameValuePair "scheduled_action_${id}" {
      alias = "Scheduled action: ${action.name}";
      mode = "parallel";
      trigger = [
        {
          trigger = "event";
          event_type = "remembrance_ringing";
        }
      ];
      variables.due = ''
        ${lib.ha.remembrance.jinja}
        {%- set ns = namespace(ids=[]) -%}
        {%- for item in trigger.event.data['items'] if scheduled_action(item, [${builtins.toJSON action.name}]) -%}
          {%- set ns.ids = ns.ids + [item.id] -%}
        {%- endfor -%}
        {{ ns.ids }}
      '';
      condition = [
        {
          condition = "template";
          value_template = "{{ due | count > 0 }}";
        }
      ];
      action = action.steps ++ [
        {
          action = "remembrance.dismiss";
          data.id = "{{ due }}";
        }
      ];
    }
  ) cfg;
}
