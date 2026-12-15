{ lib, ... }:
let
  inherit (lib.ha) voice;

  defaultWakePlaylist = "500 random tracks (from library)";

  actionKey = "Aktion";

  everyDay = [
    "mon"
    "tue"
    "wed"
    "thu"
    "fri"
    "sat"
    "sun"
  ];
  dayNames = lib.listToAttrs (lib.zipListsWith lib.nameValuePair everyDay voice.weekdays);
  dayAdverbs = lib.mapAttrs (_: name: lib.toLower name + "s") dayNames;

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
      day:
      repeat
        [
          dayAdverbs.${day}
          "jeden ${dayNames.${day}}"
        ]
        [ day ]
    ) everyDay;
  repeatTags = map (i: "wecker_tag${toString i}") [
    1
    2
    3
  ];

  # Earliest hour wins, 0:00 last: "um 7" is 7:00, not 19:00.
  clockReading = ''
    {%- if zeit is none or zeit.value.grain == 'day' -%}{{ none }}
    {%- else -%}
      {%- set ns = namespace(best=zeit.value['values'][0].value) -%}
      {%- for reading in zeit.value['values'] -%}
        {%- if (as_datetime(reading.value).hour or 24) < (as_datetime(ns.best).hour or 24) -%}
          {%- set ns.best = reading.value -%}
        {%- endif -%}
      {%- endfor -%}
      {{ ns.best }}
    {%- endif -%}
  '';

  # No hyphen after a number: Pocket TTS garbles "5-Minuten".
  timerName = ''
    {%- macro timer_name(t) -%}
      {%- set d = t.duration | float(0) | round(0) | int -%}
      {%- if t.label -%}{{ t.label }}-Timer
      {%- elif d == 3600 -%}Ein-Stunden-Timer
      {%- elif d == 60 -%}Ein-Minuten-Timer
      {%- elif d % 3600 == 0 -%}{{ d // 3600 }} Stunden Timer
      {%- elif d < 3600 and d % 60 == 0 -%}{{ d // 60 }} Minuten Timer
      {%- elif d < 60 -%}{{ d }} Sekunden Timer
      {%- else -%}Timer über {{ dauer(d) }}
      {%- endif -%}
    {%- endmacro -%}
  '';
  tage = ''
    {%- macro tage(days) -%}
      {%- set namen = ${builtins.toJSON dayAdverbs} -%}
      {%- if days | length == 7 -%}jeden Tag
      {%- elif days | length == 5 and 'sat' not in days and 'sun' not in days -%}werktags
      {%- elif days | length == 2 and 'sat' in days and 'sun' in days -%}am Wochenende
      {%- else -%}
        {%- set ns = namespace(n=[]) -%}
        {%- for d in days -%}{%- set ns.n = ns.n + [namen[d]] -%}{%- endfor -%}
        {{- und(ns.n) -}}
      {%- endif -%}
    {%- endmacro -%}
  '';
  wannGeplant = ''
    {%- macro wann_geplant(res) -%}
      {%- set i = res['items'][0] -%}
      {%- if res.days -%}{{ tage(res.days) }} um {{ uhrzeit(as_local(as_datetime(i.start))) }}
      {%- else -%}{{ zeitpunkt(i.start) }}
      {%- endif -%}
    {%- endmacro -%}
  '';
  timerChoices = ''
    {%- macro timer_choices(items) -%}
      {%- set ns = namespace(n=[]) -%}
      {%- for t in items -%}{%- set ns.n = ns.n + ['einen ' ~ timer_name(t)] -%}{%- endfor -%}
      Du hast {{ items | length }} Timer: {{ und(ns.n) }}.
    {%- endmacro -%}
  '';
  erinnerungChoices = ''
    {%- macro erinnerung_choices(items) -%}
      Du hast {{ items | length }} Erinnerungen: {{ und(items | map(attribute='label') | map('regex_replace', '^', 'an ') | list) }}.
    {%- endmacro -%}
  '';
  vorlauf = ''
    {%- macro vorlauf(t) -%}
      {%- set lead = t.offset | default(0) | float(0) -%}
      {{- ' in ' ~ dauer(lead) if lead >= 60 else "" -}}
    {%- endmacro -%}
  '';
  ort = ''
    {%- macro ort(t, places) -%}
      {%- set calendar = 'main' if t.calendar == 'main' else t.calendar_name -%}
      {{- t.location if t.location and calendar in places else "" -}}
    {%- endmacro -%}
  '';
  erinnerungen = ''
    {%- macro erinnerungen(items, places) -%}
      {%- if items | length == 1 -%}
        {%- set t = items[0] -%}
        {%- set p = ort(t, places) -%}
        Hier ist deine Erinnerung: {{ t.label }}{{ vorlauf(t) }}.{{ ' Ort: ' ~ p ~ '.' if p else "" }}
      {%- else -%}
        {%- set ordinals = ['erstens', 'zweitens', 'drittens', 'viertens', 'fünftens', 'sechstens', 'siebtens', 'achtens', 'neuntens', 'zehntens'] -%}
        {%- set ns = namespace(parts=[]) -%}
        {%- for t in items -%}
          {%- set p = ort(t, places) -%}
          {%- set ordinal = ordinals[loop.index0] if loop.index0 < 10 else loop.index ~ '.' -%}
          {%- set ns.parts = ns.parts + [ordinal ~ ', ' ~ t.label ~ vorlauf(t) ~ (', Ort: ' ~ p if p else "")] -%}
        {%- endfor -%}
        Hier sind {{ items | length }} Erinnerungen für dich: {{ ns.parts[:-1] | join('; ') }}; und {{ ns.parts[-1] }}.
      {%- endif -%}
    {%- endmacro -%}
  '';
  scheduledAction = ''
    {%- macro scheduled_action(item, known) -%}
      {%- set m = (item.description or "") | regex_findall('(?im)^\s*${actionKey}\s*:\s*(.*?)\s*$') -%}
      {{- m[0] if item.kind == 'reminder' and item.calendar == 'main' and m and m[0] in known else "" -}}
    {%- endmacro -%}
  '';
  aktionen = ''
    {%- macro aktionen(names) -%}
      {%- for name in names -%}Führe geplante Aktion aus: {{ name }}.{{ ' ' if not loop.last else "" }}{%- endfor -%}
    {%- endmacro -%}
  '';
  # `(?!\w)`, not `\b`: Jinja reads `\b` in a string as a backspace.
  wakePlaylist = ''
    {%- macro wake_playlist(description) -%}
      {%- set m = (description or "") | regex_findall('(?im)^\s*musik(?!\w)\s*:?\s*(.*?)\s*$') -%}
      {{- (m[0] or "${defaultWakePlaylist}") if m else "" -}}
    {%- endmacro -%}
  '';
  wakeGentle = ''
    {%- macro wake_gentle(description) -%}
      {{- "1" if (description or "") | regex_search('(?im)^\s*sanft\s*$') else "" -}}
    {%- endmacro -%}
  '';
in
rec {
  inherit defaultWakePlaylist actionKey;

  jinja = lib.concatStrings [
    voice.jinja
    timerName
    tage
    wannGeplant
    timerChoices
    erinnerungChoices
    vorlauf
    ort
    erinnerungen
    scheduledAction
    aktionen
    wakePlaylist
    wakeGentle
  ];

  repeatSlots = "{wecker_tag1}[ und {wecker_tag2}[ und {wecker_tag3}]]";
  repeatLists = lib.genAttrs repeatTags (_: {
    values = dayValues;
  });
  repeatDays = "{{ ((wecker_tag1 | default([])) + (wecker_tag2 | default([])) + (wecker_tag3 | default([]))) | unique | list }}";

  askWhich = set: text: {
    type = set;
    text = "{% if action_response.status == 'ambiguous' %}${text}{% endif %}";
  };

  askIf = set: reason: text: {
    type = set;
    text = "{% if action_response.reason == '${reason}' %}${text}{% endif %}";
  };

  failed = ''
    {%- elif res.reason == 'in_the_past' -%}Dieser Zeitpunkt ist schon vorbei.
    {%- elif res.reason == 'calendar_error' -%}Ich komme gerade nicht an den Kalender.
  '';

  readClock = [
    { variables.uhr = clockReading; }
    {
      variables = {
        time = "{{ as_datetime(uhr).strftime('%H:%M') if uhr else '' }}";
        date = "{{ as_datetime(uhr or zeit.value.value).date() if zeit else '' }}";
      };
    }
  ];

  readRepeatingTime =
    text:
    [ { variables.days = repeatDays; } ]
    ++ readTime text
    ++ [ (voice.stopIf "{{ zeit is none }}" "no time") ]
    ++ readClock
    ++ [ (voice.stopIf "{{ time == '' }}" "vague time") ];

  readTime =
    text:
    voice.read "duckling" [ "time" ] text
    ++ [
      { variables.zeit = voice.moment "duckling"; }
      (voice.stopIf "{{ zeit is none and duckling.entities | selectattr('dim', 'eq', 'time') | list | count > 0 }}" "vague time")
    ];

  withoutTime = ''
    {%- set rest = text[:zeit.start] ~ ' ' ~ text[zeit.end:] if zeit else text -%}
    {%- set rest = rest | regex_replace('\s+', ' ') | trim(' ,.') -%}
    {{- rest | regex_replace('^((an|für|mit|dass|daran,? dass) )*', "", ignorecase=True) | trim(' ,.') -}}
  '';

  callService =
    service: data: said:
    [
      { variables.said = said; }
      {
        action = "remembrance.${service}";
        inherit data;
        response_variable = "r";
      }
    ]
    ++ voice.respond "{{ dict(r, **said) }}";
}
