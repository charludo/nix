{ lib, config, ... }:
let
  r = lib.ha.remembrance;
  inherit (r) area callService;
  days = r.repeatDays;
in
{
  hass.voice.intents = {
    # "Lass Botty werktags um 11 Uhr das Wohnzimmer reinigen", "Lass Botty
    # morgen um 9 die Küche reinigen": a reminder whose description names the
    # action (`hass.scheduledActions`); the automation for it runs when the
    # reminder rings. Repeating with days, else once.
    AktionPlanen = {
      sentences = [
        "Lass Botty {remembrance_text:text} {botty_aktion} (reinigen|saugen)"
        "Lass Botty ${r.repeatSlots} {remembrance_text:text} {botty_aktion} (reinigen|saugen)"
      ];
      lists = r.repeatLists // {
        remembrance_text.wildcard = true;
        botty_aktion.values = lib.concatMap (
          action:
          map (said: {
            "in" = said;
            out = action.name;
          }) action.said
        ) (lib.attrValues config.hass.scheduledActions);
      };
      script = {
        action = [
          { variables = { inherit days; }; }
        ]
        ++ r.readTime "{{ text }}"
        ++ [ (r.stopIf "{{ zeit is none }}" "no time") ]
        ++ r.readClock
        ++ [ (r.stopIf "{{ time == '' }}" "vague time") ]
        ++ callService "reminder_create" {
          label = "{{ botty_aktion }}";
          at = "{{ date ~ ' ' ~ time }}";
          days = "{{ days }}";
          description = "${r.actionKey}: {{ botty_aktion }}";
          inherit area;
        } { inherit days; };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- if res.status == 'ok' -%}
            {%- set i = res['items'][0] -%}
            {%- if res.days -%}Okay, {{ botty_aktion }} {{ tage(res.days) }} um {{ uhrzeit(as_local(as_datetime(i.start))) }} geplant.
            {%- else -%}Okay, {{ botty_aktion }} {{ zeitpunkt(i.start) }} geplant.
            {%- endif -%}
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
    };
  };
}
