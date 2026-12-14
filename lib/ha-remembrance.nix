{ lib, ... }:
# Building blocks for voice intents on top of hass-remembrance (timers,
# reminders, alarms): Duckling reads what was said (`duckling.parse`), one
# remembrance action acts on it, and Jinja macros speak the answer. German
# only.
let
  inherit (lib.ha) voice;

  # Alarms with a "Musik: <request>" line in their description wake up to
  # what mallard plays for the request (just "Musik": this playlist)
  # instead of the chime.
  defaultWakePlaylist = "500 random tracks (from library)";

  # Reminders with a "<actionKey>: <name>" line in their description are
  # scheduled actions (see `scheduledAction`).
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
      day: repeat [ "${lib.toLower dayNames.${day}}s" "jeden ${dayNames.${day}}" ] [ day ]
    ) everyDay;
  repeatTags = map (i: "wecker_tag${toString i}") [
    1
    2
    3
  ];

  # Duckling's answer to `action`, in `variable`. Without an answer
  # (Duckling unreachable) the script stops.
  readWith = action: variable: data: [
    {
      inherit action data;
      response_variable = variable;
      continue_on_error = true;
    }
    (stopIf "{{ ${variable} is not defined }}" "duckling unavailable")
  ];

  # Step: stop here when `condition` (a template) holds, with
  # `{status: invalid, reason}` as the response the speech reads.
  stopIf = condition: reason: {
    "if" = [
      {
        condition = "template";
        value_template = condition;
      }
    ];
    "then" = voice.respond {
      status = "invalid";
      inherit reason;
    };
  };

  # Of `zeit`'s readings, the one with the earliest hour, 0:00 last: "um 7"
  # is 7:00, not 19:00. Its date too: "um 7" at 8:00 is tomorrow. none for a
  # day without a time.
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

  # "Nudel-Timer", "5 Minuten Timer", "Timer über 1 Stunde und 30 Minuten"
  # (no hyphen after a number: Pocket TTS's normaliser doesn't spell out
  # "5-Minuten" and garbles it)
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
  # "werktags", "jeden Tag", "am Wochenende", "montags und mittwochs"
  # (weekdays as `mon`…`sun`)
  tage = ''
    {%- macro tage(days) -%}
      {%- set namen = ${builtins.toJSON (lib.mapAttrs (_: name: lib.toLower name + "s") dayNames)} -%}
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
  # "werktags um 7 Uhr" for a repeat, "morgen um 7 Uhr" for a single time: when
  # the first item `i` of the response `res` is
  wannGeplant = ''
    {%- macro wann_geplant(res, i) -%}
      {%- if res.days -%}{{ tage(res.days) }} um {{ uhrzeit(as_local(as_datetime(i.start))) }}
      {%- else -%}{{ zeitpunkt(i.start) }}
      {%- endif -%}
    {%- endmacro -%}
  '';
  # "Du hast 2 Timer: einen 5 Minuten Timer und einen Nudel-Timer."
  timerChoices = ''
    {%- macro timer_choices(items) -%}
      {%- set ns = namespace(n=[]) -%}
      {%- for t in items -%}{%- set ns.n = ns.n + ['einen ' ~ timer_name(t)] -%}{%- endfor -%}
      Du hast {{ items | length }} Timer: {{ und(ns.n) }}.
    {%- endmacro -%}
  '';
  # "Du hast 2 Wecker: morgen um 7 Uhr und am Samstag um 8:30 Uhr."
  weckerChoices = ''
    {%- macro wecker_choices(items) -%}
      {%- set ns = namespace(n=[]) -%}
      {%- for i in items -%}{%- set ns.n = ns.n + [zeitpunkt(i.next_ring or i.start)] -%}{%- endfor -%}
      Du hast {{ items | length }} Wecker: {{ und(ns.n) }}.
    {%- endmacro -%}
  '';
  # "Du hast 2 Erinnerungen: an Zahnarzt und an Blumen gießen."
  erinnerungChoices = ''
    {%- macro erinnerung_choices(items) -%}
      Du hast {{ items | length }} Erinnerungen: {{ und(items | map(attribute='label') | map('regex_replace', '^', 'an ') | list) }}.
    {%- endmacro -%}
  '';
  # " in 30 Minuten" for a reminder that rings that long before its start
  vorlauf = ''
    {%- macro vorlauf(t) -%}
      {%- set lead = t.offset | default(0) | float(0) -%}
      {{- ' in ' ~ dauer(lead) if lead >= 60 else "" -}}
    {%- endmacro -%}
  '';
  # The place of a reminder, only for the calendars in `places` (`main`, or a
  # calendar's name)
  ort = ''
    {%- macro ort(t, places) -%}
      {%- set calendar = 'main' if t.calendar == 'main' else t.calendar_name -%}
      {{- t.location if t.location and calendar in places else "" -}}
    {%- endmacro -%}
  '';
  # "Hier ist deine Erinnerung: Zahnarzt in 30 Minuten. Ort: Praxis." for one,
  # "Hier sind 3 Erinnerungen für dich: erstens, A; zweitens, B; und drittens,
  # C." for several (the lead time and place per item, after its label)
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
  # The name of the scheduled action in an item's "Aktion: <name>" line, if
  # the item is of the main calendar and the name is in `known`; "" otherwise
  scheduledAction = ''
    {%- macro scheduled_action(item, known) -%}
      {%- set m = (item.description or "") | regex_findall('(?im)^\s*${actionKey}\s*:\s*(.*?)\s*$') -%}
      {{- m[0] if item.kind == 'reminder' and item.calendar == 'main' and m and m[0] in known else "" -}}
    {%- endmacro -%}
  '';
  # "Führe geplante Aktion aus: A. Führe geplante Aktion aus: B."
  aktionen = ''
    {%- macro aktionen(names) -%}
      {%- for name in names -%}Führe geplante Aktion aus: {{ name }}.{{ ' ' if not loop.last else "" }}{%- endfor -%}
    {%- endmacro -%}
  '';
  # The playlist an alarm wakes up to, "" if none
  wakePlaylist = ''
    {%- macro wake_playlist(description) -%}
      {%- set m = (description or "") | regex_findall('(?im)^\s*musik\s*:?\s*(.*?)\s*$') -%}
      {{- (m[0] or "${defaultWakePlaylist}") if m else "" -}}
    {%- endmacro -%}
  '';
  # "1" if the alarm gets louder gently ("Sanft" line), "" if it rings at
  # full volume
  wakeGentle = ''
    {%- macro wake_gentle(description) -%}
      {{- "1" if (description or "") | regex_search('(?im)^\s*sanft\s*$') else "" -}}
    {%- endmacro -%}
  '';
in
rec {
  inherit defaultWakePlaylist actionKey stopIf;
  inherit (voice) area;

  # Jinja macros, prepended to a template that uses them: the general ones
  # of `lib.ha.voice.jinja`, then these. `t` is an item as remembrance's
  # actions and events return it.
  jinja = lib.concatStrings [
    voice.jinja
    timerName
    tage
    wannGeplant
    timerChoices
    weckerChoices
    erinnerungChoices
    vorlauf
    ort
    erinnerungen
    scheduledAction
    aktionen
    wakePlaylist
    wakeGentle
  ];

  # Up to three repeats: "montags und donnerstags". They never reach Duckling.
  repeatSlots = "{wecker_tag1}[ und {wecker_tag2}[ und {wecker_tag3}]]";
  repeatLists = lib.genAttrs repeatTags (_: {
    values = dayValues;
  });
  repeatDays = "{{ ((wecker_tag1 | default([])) + (wecker_tag2 | default([])) + (wecker_tag3 | default([]))) | unique | list }}";

  # An intent_script `reprompt` asking for the answer set `set` (closest_intent)
  # when the action found several matching items.
  askWhich = set: text: {
    type = set;
    text = "{% if action_response.status == 'ambiguous' %}${text}{% endif %}";
  };

  # Answers to a failed calendar write, as Jinja `elif` branches on `res`.
  failed = ''
    {%- elif res.reason == 'in_the_past' -%}Dieser Zeitpunkt ist schon vorbei.
    {%- elif res.reason == 'calendar_error' -%}Ich komme gerade nicht an den Kalender.
  '';

  # Answers to something Duckling couldn't read, as Jinja `elif` branches on
  # `res`: the reasons of `duckling.time`, which the reading steps below
  # answer with too.
  notUnderstood = ''
    {%- elif res.reason == 'vague time' -%}Bitte sag mir eine genaue Uhrzeit.
    {%- elif res.reason == 'no time' -%}Ich habe keine Uhrzeit verstanden.
    {%- elif res.reason == 'duckling unavailable' -%}Ich kann gerade keine Zeitangaben lesen.
  '';

  # Steps: Duckling reads `text` (a template) for the dimensions `dims`
  # (`duckling.parse`), its answer in `variable`.
  read =
    variable: dims: text:
    readWith "duckling.parse" variable { inherit text dims; };

  # Steps: Duckling reads the stretch of time in `text` (a template) into
  # `wann` (`from`, `to`); the script stops with the reason when it can't.
  readSpan =
    text:
    readWith "duckling.time" "wann" { inherit text; }
    ++ [ (stopIf "{{ wann.status != 'ok' }}" "{{ wann.reason }}") ];

  # The first duration in Duckling's answer `d`, in seconds; none without one.
  seconds =
    d:
    "{{ ${d}.entities | selectattr('dim', 'eq', 'duration') | map(attribute='value.normalized.value') | first | default(none) }}";

  # The first time in Duckling's answer `d` that is one moment or one day,
  # as a Duckling entity (none without one): `value.value` is when,
  # `value.grain` `day` a day without a time.
  moment =
    d:
    "{{ ${d}.entities | selectattr('dim', 'eq', 'time') | selectattr('value.type', 'eq', 'value') | selectattr('value.grain', 'in', ['day', 'hour', 'minute', 'second']) | first | default(none) }}";

  # Steps: the `time` ("HH:MM") and the `date` of the clock reading in `zeit`,
  # "" for what wasn't said.
  readClock = [
    { variables.uhr = clockReading; }
    {
      variables = {
        time = "{{ as_datetime(uhr).strftime('%H:%M') if uhr else '' }}";
        date = "{{ as_datetime(uhr or zeit.value.value).date() if zeit else '' }}";
      };
    }
  ];

  # Steps: the days of a repeat (`repeatDays`) and the time of day in `text`
  # into `days`, `time` and `date`. Without a clock time the script stops.
  readRepeatingTime =
    text:
    [ { variables.days = repeatDays; } ]
    ++ readTime text
    ++ [ (stopIf "{{ zeit is none }}" "no time") ]
    ++ readClock
    ++ [ (stopIf "{{ time == '' }}" "vague time") ];

  # Steps: the moment in `text` into `zeit`. A time that is neither a moment
  # nor a day ("morgen früh", "nächste Woche") stops the script.
  readTime =
    text:
    read "duckling" [ "time" ] text
    ++ [
      { variables.zeit = moment "duckling"; }
      (stopIf "{{ zeit is none and duckling.entities | selectattr('dim', 'eq', 'time') | list | count > 0 }}" "vague time")
    ];

  # `text` without the time in `zeit` and without a leading "an", "für",
  # "mit", "dass" or "daran, dass": what a reminder is about.
  withoutTime = ''
    {%- set rest = text[:zeit.start] ~ ' ' ~ text[zeit.end:] if zeit else text -%}
    {%- set rest = rest | regex_replace('\s+', ' ') | trim(' ,.') -%}
    {{- rest | regex_replace('^((an|für|mit|dass|daran,? dass) )*', "", ignorecase=True) | trim(' ,.') -}}
  '';

  # Steps: call `remembrance.<service>` with `data` and stop with its
  # response, plus `said` (templates: what was read, for the speech). The
  # speech reads it as `action_response`.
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
