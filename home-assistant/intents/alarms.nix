{ lib, ... }:
let
  r = lib.ha.remembrance;
  inherit (r) area callService;

  everyDay = [
    "mon"
    "tue"
    "wed"
    "thu"
    "fri"
    "sat"
    "sun"
  ];
  names = {
    mon = "Montag";
    tue = "Dienstag";
    wed = "Mittwoch";
    thu = "Donnerstag";
    fri = "Freitag";
    sat = "Samstag";
    sun = "Sonntag";
  };
  # A repeat as said ("werktags", "jeden Montag", "samstags"), as weekdays.
  repeat =
    words: days:
    map (word: {
      "in" = word;
      out = days;
    }) words;
  dayValues =
    repeat [ "werktags" "wochentags" "Montag bis Freitag" ] (lib.take 5 everyDay)
    ++ repeat [ "täglich" "jeden Tag" ] everyDay
    ++ repeat [ "am Wochenende" ] (lib.drop 5 everyDay)
    ++ lib.concatMap (
      day: repeat [ "${lib.toLower names.${day}}s" "jeden ${names.${day}}" ] [ day ]
    ) everyDay;
  # Up to three repeats: "montags und donnerstags". They never reach Duckling.
  tage = "{wecker_tag1}[ und {wecker_tag2}[ und {wecker_tag3}]]";
  days = "{{ ((wecker_tag1 | default([])) + (wecker_tag2 | default([])) + (wecker_tag3 | default([]))) | unique | list }}";

  # `text`: when, as said ("um 7", "morgen um 6:30", "für Samstag").
  # Prepositions stay in it: "7" alone isn't a time.
  lists = {
    remembrance_text.wildcard = true;
    wecker_tag1.values = dayValues;
    wecker_tag2.values = dayValues;
    wecker_tag3.values = dayValues;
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

  # Steps: the alarm's `time` ("HH:MM") and `date` from `zeit`, "" for what
  # wasn't said.
  readAlarmTime = [
    { variables.uhr = r.clockReading; }
    {
      variables = {
        time = "{{ as_datetime(uhr).strftime('%H:%M') if uhr else '' }}";
        date = "{{ as_datetime(uhr or zeit.value.value).date() if zeit else '' }}";
      };
    }
  ];

  # Delete alarms as said (see `WeckerLoeschen`); `all` for "alle Wecker …".
  # Alarms named by a time or by days go together: every alarm at 7 for
  # "Wecker um 7 löschen".
  deleteAlarms =
    all: sentences:
    let
      said = {
        inherit days;
        date = "{{ date }}";
        time = "{{ time }}";
      };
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
        ++ readAlarmTime
        ++ lib.optional (!all) (r.stopIf "{{ time == '' }}" "no clock")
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
            "else" = callService "alarm_skip" {
              date = "{{ date }}";
              time = "{{ time }}";
              all = true;
              inherit area;
            } said;
          }
        ];
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- set um = ' um ' ~ uhrzeit(as_datetime('2000-01-01T' ~ res.time)) if res.status == 'ok' and res.time else "" -%}
          {%- if res.status == 'ok' and res.days -%}Alle Wecker {{ tage(res.days) }}{{ um }} gelöscht.
          {%- elif res.status == 'ok' and res.time -%}Wecker für {{ datum(res.date ~ 'T00:00:00') }}{{ um }} gelöscht.
          {%- elif res.status == 'ok' -%}Alle Wecker für {{ datum(res.date ~ 'T00:00:00') }} gelöscht.
          {%- elif res.status == 'no_match' -%}Da ist kein Wecker.
          {%- elif res.reason == 'no clock' -%}Welche Uhrzeit? Oder sag „alle Wecker“.
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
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
        ++ r.readTime "{{ text }}"
        ++ [ (r.stopIf "{{ zeit is none }}" "no time") ]
        ++ readAlarmTime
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
          ${r.notUnderstood}
          ${r.failed}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
    };

    # "Wecker [für|um] <wann> löschen", "<wann> Wecker löschen", "Wecker
    # werktags um 6 löschen". With days, every alarm on exactly those days
    # (at that time); otherwise the occurrence on that day (a one-off alarm
    # is gone). Without a time it fails: a whole day or repeat needs "alle"
    # (`WeckerAlleLoeschen`).
    WeckerLoeschen = deleteAlarms false [
      "Wecker {remembrance_text:text} löschen"
      "Wecker ${tage} {remembrance_text:text} löschen"
      "{remembrance_text:text} Wecker löschen"
    ];
    # "Alle Wecker für morgen löschen", "Alle Wecker werktags löschen".
    WeckerAlleLoeschen = deleteAlarms true [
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
