{ lib, ... }:
let
  r = lib.ha.remembrance;
  inherit (r) area callService;

  # `text`: what about and when, as said.
  lists.remembrance_text.wildcard = true;
in
{
  hass.voice.intents = {
    # "Erinnere mich morgen um 10 Uhr vormittags an xyz", "Erinnerung an
    # xyz am 17. April um 5 Uhr nachmittags", "Erinnerung für xyz in 10
    # Minuten": the time Duckling reads, what about is the rest. A day
    # without a time: 9:00 that day.
    ErinnerungStellen = {
      sentences = [
        "Erinnere mich {remembrance_text:text}"
        "Erinnerung {remembrance_text:text}"
        # "Stelle eine Erinnerung für in drei Tagen mit <was>" (Nov 17).
        "(Stelle|Erstelle) [mir] eine Erinnerung {remembrance_text:text}"
      ];
      inherit lists;
      script = {
        action =
          r.readTime "{{ text }}"
          ++ [
            (r.stopIf "{{ zeit is none }}" "no time")
            {
              variables.at = "{{ as_datetime(zeit.value.value).date() ~ ' 09:00' if zeit.value.grain == 'day' else zeit.value.value }}";
            }
            { variables.about = r.withoutTime; }
            (r.stopIf "{{ about == '' }}" "no summary")
          ]
          ++ callService "reminder_create" {
            label = "{{ about }}";
            at = "{{ at }}";
            inherit area;
          } { };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- if res.status == 'ok' -%}
            {%- set i = res['items'][0] -%}
            Okay, Erinnerung {{ zeitpunkt(i.start) }}: {{ i.label }}.
          {%- elif res.reason == 'no summary' -%}Woran soll ich dich erinnern?
          {%- elif res.reason == 'no time' -%}Wann?
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
        reprompt = {
          type = "erinnerung_was_wann";
          text = "{{ {'no summary': 'Woran soll ich dich erinnern?', 'no time': 'Wann?'}[action_response.reason] | default('') }}";
        };
      };
      # What is missing, said after what is there: "Erinnere mich morgen um 10
      # Uhr" + "Zahnarzt", or "Erinnere mich an Zahnarzt" + "morgen um 10 Uhr".
      answers.erinnerung_was_wann = [
        {
          sentences = [ "{remembrance_text:antwort}" ];
          command = "Erinnere mich {text} {antwort}";
        }
      ];
    };

    # "Was steht an" (today), "Was steht <wann> an": "morgen", "Dienstag",
    # "nächsten Samstag", "am 17. April", "nächste Woche".
    ErinnerungenHeute = {
      sentences = [
        "Was steht an"
        "Was steht {remembrance_text:text} an"
      ];
      inherit lists;
      continuations = [
        {
          sentences = [ "{remembrance_text:zeit}" ];
          command = "Was steht {zeit} an";
        }
      ];
      script = {
        action =
          r.readSpan "{{ text | default('heute') }}"
          ++
            callService "query"
              {
                kind = "reminder";
                from = "{{ wann['from'] }}";
                to = "{{ wann['to'] }}";
              }
              {
                from = "{{ wann['from'] }}";
                to = "{{ wann['to'] }}";
              };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- set items = res['items'] -%}
          {%- if res.status == 'ok' -%}
            {%- set one_day = (as_datetime(res.to) - as_datetime(res['from'])).total_seconds() <= 86400 -%}
            {%- set tag = datum(res['from']) -%}
            {%- set tag = tag[:1] | upper ~ tag[1:] -%}
            {%- if not items -%}{{ tag if one_day else 'Da' }} steht nichts an.
            {%- elif one_day -%}
              {{ tag }}:
              {%- for i in items %} um {{ uhrzeit(as_local(as_datetime(i.start))) }} {{ i.label }}{{ ',' if not loop.last else '.' }}
              {%- endfor -%}
            {%- else -%}
              {{ items | length }} {{ 'Erinnerung' if items | length == 1 else 'Erinnerungen' }}:
              {%- for i in items %} {{ zeitpunkt(i.start) }} {{ i.label }}{{ ',' if not loop.last else '.' }}
              {%- endfor -%}
            {%- endif -%}
          ${r.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
    };

    # "Erinnerung an <was/wann> löschen", "Lösche [die|meine] Erinnerung an
    # <was/wann>": what about ("den Zahnarzt"), when ("morgen um 9"), or both.
    ErinnerungLoeschen = {
      sentences = [
        "Erinnerung an {remembrance_text:text} löschen"
        "Lösche [die|meine] Erinnerung an {remembrance_text:text}"
      ];
      inherit lists;
      script = {
        action =
          r.readTime "{{ text }}"
          ++ [
            {
              variables = {
                date = "{{ as_datetime(zeit.value.value).date() if zeit else '' }}";
                time = "{{ as_datetime(zeit.value.value).strftime('%H:%M') if zeit and zeit.value.grain in ['hour', 'minute'] else '' }}";
                about = r.withoutTime;
              };
            }
          ]
          ++ callService "reminder_delete" {
            label = "{{ about }}";
            date = "{{ date }}";
            time = "{{ time }}";
            inherit area;
          } { };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- if res.status == 'ok' -%}
            {%- set i = res['items'][0] -%}
            Erinnerung {{ zeitpunkt(i.start) }} an {{ i.label }} gelöscht.
          {%- elif res.status == 'ambiguous' -%}{{ erinnerung_choices(res.candidates) }} Welche meinst du?
          {%- elif res.status == 'no_match' -%}Diese Erinnerung gibt es nicht.
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
        reprompt = r.askWhich "erinnerung_loeschen" "Welche Erinnerung meinst du?";
      };
      answers.erinnerung_loeschen = [
        {
          sentences = [ "{remembrance_text:was}" ];
          command = "Lösche die Erinnerung an {was}";
        }
      ];
    };
  };
}
