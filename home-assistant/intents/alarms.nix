{ lib, ... }:
let
  r = lib.ha.remembrance;
  inherit (r) area callService;

  tage = r.repeatSlots;
  days = r.repeatDays;

  # `text`: when, as said ("um 7", "morgen um 6:30", "für Samstag").
  # Prepositions stay in it: "7" alone isn't a time.
  lists = r.repeatLists // {
    remembrance_text.wildcard = true;
    wecker_sanft.values = [
      "sanft"
      "sanften"
    ];
    wecker_musik.values = [ "mit Musik" ];
    wecker_wunsch.wildcard = true;
  };

  # "sanft", "mit Musik" (the default wake-up playlist) or a request for
  # mallard, resolved when the alarm rings. Passed on as the alarm's
  # description, which the ring script reads ("Sanft", "Musik", "Musik:
  # <request>"). Slots, as the script only sees what a slot caught.
  description = ''
    {%- set music = 'Musik: ' ~ wecker_wunsch if wecker_wunsch is defined else ('Musik' if wecker_musik is defined else "") -%}
    {{- ['Sanft' if wecker_sanft is defined else "", music] | select | join('\n') -}}
  '';

  # Delete alarms as said (see `WeckerLoeschen`). `mode`: `all` for "alle
  # Wecker …", `ask` asks "only the next, or the series?" when one of the
  # alarms repeats, `next` skips the next occurrence, `series` deletes the
  # repeating alarms of that time with all their occurrences, `every` is
  # `series` for a clock time and `all` without one.
  # Alarms named by a time or by days go together: every alarm at 7 for
  # "Wecker um 7 löschen".
  deleteAlarms =
    mode: sentences:
    let
      said = {
        inherit days;
        date = "{{ date }}";
        time = "{{ time }}";
        series = if mode == "every" then "{{ time != '' and not days }}" else mode == "series";
      };
      skipAll = callService "skip" {
        kind = "alarm";
        date = "{{ date }}";
        time = "{{ time }}";
        all = true;
        inherit area;
      } said;
      deleteSeries = [
        {
          action = "remembrance.query";
          data = {
            kind = "alarm";
            time = "{{ time }}";
            inherit area;
          };
          response_variable = "found";
        }
        { variables.ids = "{{ found['items'] | selectattr('recurring') | map(attribute='id') | list }}"; }
        (r.stopIf "{{ ids == [] }}" "no series")
      ]
      ++ callService "alarm_delete" { id = "{{ ids }}"; } said;
      ask = [
        {
          action = "remembrance.query";
          data = {
            kind = "alarm";
            time = "{{ time }}";
            date = "{{ date }}";
            inherit area;
          };
          response_variable = "found";
        }
        {
          "if" = [
            {
              condition = "template";
              value_template = "{{ found['items'] | selectattr('recurring') | list | count > 0 }}";
            }
          ];
          "then" = [
            {
              variables.r = {
                status = "invalid";
                reason = "series";
                items = "{{ found['items'] | selectattr('recurring') | list }}";
              };
            }
            {
              stop = "";
              response_variable = "r";
            }
          ];
        }
      ];
    in
    {
      inherit sentences lists;
      script = {
        action = [
          {
            variables = {
              inherit days;
              zeit = "{{ none }}";
            };
          }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ text is defined }}";
              }
            ];
            "then" = r.readTime "{{ text }}";
          }
          (r.stopIf "{{ zeit is none and not days }}" "no time")
        ]
        ++ r.readClock
        ++ lib.optional (
          !lib.elem mode [
            "all"
            "every"
          ]
        ) (r.stopIf "{{ time == '' }}" "no clock")
        ++ [
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ days != [] }}";
              }
            ];
            "then" = callService "alarm_delete" {
              days = "{{ days }}";
              time = "{{ time }}";
              all = true;
              inherit area;
            } said;
            "else" =
              lib.optionals (mode == "ask") ask
              ++ (
                if mode == "series" then
                  deleteSeries
                else if mode == "every" then
                  [
                    {
                      "if" = [
                        {
                          condition = "template";
                          value_template = "{{ time != '' }}";
                        }
                      ];
                      "then" = deleteSeries;
                      "else" = skipAll;
                    }
                  ]
                else
                  skipAll
              );
          }
        ];
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- set um = ' um ' ~ uhrzeit(as_datetime('2000-01-01T' ~ res.time)) if res.status == 'ok' and res.time else "" -%}
          {%- if res.status == 'ok' and res.series -%}Die ganze Serie um {{ uhrzeit(as_datetime('2000-01-01T' ~ res.time)) }} gelöscht.
          {%- elif res.status == 'ok' and res.days -%}Alle Wecker {{ tage(res.days) }}{{ um }} gelöscht.
          {%- elif res.status == 'ok' and res.time -%}Wecker für {{ datum(res.date ~ 'T00:00:00') }}{{ um }} gelöscht.
          {%- elif res.status == 'ok' -%}Alle Wecker für {{ datum(res.date ~ 'T00:00:00') }} gelöscht.
          {%- elif res.status == 'no_match' -%}Da ist kein Wecker.
          {%- elif res.reason == 'no series' -%}Da ist kein Wecker mit Wiederholung.
          {%- elif res.reason == 'no clock' -%}Welche Uhrzeit? Oder sag „alle Wecker“.
          {%- elif res.reason == 'series' -%}Nur {{ zeitpunkt(res['items'][0].start) }}, oder die ganze Serie?
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      }
      // lib.optionalAttrs (mode == "ask") {
        reprompt = {
          type = "wecker_loeschen";
          text = "{{ {'no clock': 'Welche Uhrzeit?', 'series': 'Nur der nächste oder die ganze Serie?'}[action_response.reason] | default('') }}";
        };
      };
    }
    // lib.optionalAttrs (mode == "ask") {
      answers.wecker_loeschen = [
        {
          sentences = [ "{remembrance_text:uhr}" ];
          command = "Wecker {uhr} {text} löschen";
        }
        {
          sentences = [ "alle [Wecker]" ];
          command = "Lösche alle Wecker samt Serie {text}";
        }
        {
          sentences = [
            "[nur] [den|der] (nächsten|nächste|einzelnen|heutigen)"
            "nur [heute|morgen|einmal]"
          ];
          command = "Lösche nur den nächsten Wecker {text}";
        }
        {
          sentences = [
            "[die] ganze Serie"
            "[die] Serie"
            "komplett"
            "(den|die) ganzen"
          ];
          command = "Lösche die ganze Weckerserie {text}";
        }
      ];
    };
in
{
  hass.voice.intents = {
    # "[Stelle einen] [sanften] Wecker [werktags] [auf|für] <wann>", "Weck
    # mich [montags] [um|am] <wann> [sanft] [mit Musik|mit der Playlist
    # <playlist>]": the time Duckling reads, the repeat from the day slots.
    # Gentle only when said.
    WeckerStellen = {
      sentences = [
        "(Stelle|Stell|Setze|Setz|Mach) [einen] Wecker"
        "(Stelle|Stell|Setze|Mach) mir einen Wecker"
        "[Stelle einen] {wecker_sanft} Wecker {remembrance_text:text}"
        "[Stelle einen] {wecker_sanft} Wecker ${tage} {remembrance_text:text}"
        "[Stelle einen] Wecker {remembrance_text:text}"
        "[Stelle einen] Wecker ${tage} {remembrance_text:text}"
        "Weck mich {remembrance_text:text} {wecker_sanft} mit der Playlist {wecker_wunsch}"
        "Weck mich ${tage} {remembrance_text:text} {wecker_sanft} mit der Playlist {wecker_wunsch}"
        "Weck mich {remembrance_text:text} mit der Playlist {wecker_wunsch}"
        "Weck mich ${tage} {remembrance_text:text} mit der Playlist {wecker_wunsch}"
        "Weck mich {remembrance_text:text} {wecker_sanft} {wecker_musik}"
        "Weck mich ${tage} {remembrance_text:text} {wecker_sanft} {wecker_musik}"
        "Weck mich {remembrance_text:text} {wecker_musik}"
        "Weck mich ${tage} {remembrance_text:text} {wecker_musik}"
        "Weck mich {remembrance_text:text} {wecker_sanft}"
        "Weck mich ${tage} {remembrance_text:text} {wecker_sanft}"
        "Weck mich {remembrance_text:text}"
        "Weck mich ${tage} {remembrance_text:text}"
      ];
      inherit lists;
      script = {
        action = [
          { variables = { inherit days; }; }
        ]
        ++ r.readTime "{{ text | default('') }}"
        ++ [ (r.stopIf "{{ zeit is none }}" "no time") ]
        ++ r.readClock
        ++ [ (r.stopIf "{{ time == '' }}" "vague time") ]
        ++ callService "alarm_create" {
          time = "{{ time }}";
          days = "{{ days }}";
          date = "{{ '' if days else date }}";
          inherit area description;
        } { inherit days; };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- if res.status == 'ok' -%}
            {%- set i = res['items'][0] -%}
            {%- set sanft = 'Sanfter ' if wecker_sanft is defined else "" -%}
            {%- if res.days -%}{{ sanft }}Wecker {{ tage(res.days) }} um {{ uhrzeit(as_local(as_datetime(i.start))) }} gestellt
            {%- else -%}{{ sanft }}Wecker {{ zeitpunkt(i.start) }} gestellt
            {%- endif -%}
            {{- ', mit der Playlist ' ~ wecker_wunsch if wecker_wunsch is defined else (', mit Musik' if wecker_musik is defined else "") -}}.
          {%- elif res.reason == 'no time' -%}Für wann?
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
        reprompt = {
          type = "wecker_wann";
          text = "{% if action_response.reason == 'no time' %}Für wann?{% endif %}";
        };
      };
      answers.wecker_wann = [
        {
          sentences = [ "{remembrance_text:wann}" ];
          command = "Wecker {wann}";
        }
      ];
    };

    # "Wecker [für|um] <wann> löschen", "<wann> Wecker löschen", "Wecker
    # werktags um 6 löschen". With days, every alarm on exactly those days
    # (at that time); otherwise the occurrence on that day (a one-off alarm
    # is gone). Also verb first: "Lösche meinen 7 Uhr morgens Wecker".
    # An alarm that repeats: asks whether only the next occurrence or the
    # series goes. Without a clock time: asks for it; "alle" deletes the
    # alarms of that day (`WeckerAlleLoeschen`).
    WeckerLoeschen = deleteAlarms "ask" [
      "Wecker {remembrance_text:text} löschen"
      "Wecker ${tage} {remembrance_text:text} löschen"
      "{remembrance_text:text} Wecker löschen"
      "(Lösche|Lösch) [den|meinen] {remembrance_text:text} Wecker"
      "(Lösche|Lösch) [den|meinen] Wecker {remembrance_text:text}"
      "(Lösche|Lösch) [den|meinen] Wecker ${tage} {remembrance_text:text}"
    ];
    # The answers to `WeckerLoeschen`'s question, as a command of their own.
    WeckerNaechsterLoeschen = deleteAlarms "next" [
      "Lösche nur den nächsten Wecker {remembrance_text:text}"
    ];
    WeckerSerieLoeschen = deleteAlarms "series" [
      "Lösche die ganze Weckerserie {remembrance_text:text}"
    ];
    # "Alle Wecker für morgen löschen", "Alle Wecker werktags löschen".
    WeckerJedenLoeschen = deleteAlarms "every" [
      "Lösche alle Wecker samt Serie {remembrance_text:text}"
    ];
    WeckerAlleLoeschen = deleteAlarms "all" [
      "Alle Wecker {remembrance_text:text} löschen"
      "Alle Wecker ${tage} löschen"
      "Alle Wecker ${tage} {remembrance_text:text} löschen"
    ];

    WeckerWann = {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Wann klingelt (der|mein) [nächste|nächster] Wecker"
        "Wann geht (der|mein) [nächste|nächster] Wecker"
        "Wann ist (der|mein) [nächste|nächster] Wecker"
        "Ist ein Wecker gestellt"
      ];
      script = {
        action = callService "query" { kind = "alarm"; } { };
        speech.text = ''
          ${r.jinja}
          {%- set next = action_response['items'] | selectattr('next_ring') | sort(attribute='next_ring') | list -%}
          {%- if next -%}Der Wecker klingelt {{ zeitpunkt(next[0].next_ring) }}.
          {%- else -%}Es ist kein Wecker gestellt.
          {%- endif -%}
        '';
      };
    };
  };
}
