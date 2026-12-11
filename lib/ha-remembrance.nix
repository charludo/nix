{ lib, ... }:
# Building blocks for voice intents on top of hass-remembrance (timers,
# reminders, alarms): Duckling reads what was said (`duckling.parse`), one
# remembrance action acts on it, and Jinja macros speak the answer. German
# only.
rec {
  # Alarms with a "Musik: <request>" line in their description wake up to
  # what mallard plays for the request (just "Musik": this playlist)
  # instead of the chime.
  defaultWakePlaylist = "500 random tracks (from library)";

  # Reminders with a "<actionKey>: <name>" line in their description are
  # scheduled actions (see `scheduled_action`).
  actionKey = "Aktion";

  # Jinja macros, prepended to a template that uses them:
  #   dauer(seconds)  "1 Minute und 30 Sekunden"; whole minutes from 10 min
  #   timer_name(t)   "Nudel-Timer", "5 Minuten Timer",
  #                   "Timer über 1 Stunde und 30 Minuten"
  #                   (no hyphen after a number: Pocket TTS's normaliser
  #                   doesn't spell out "5-Minuten" and garbles it)
  #   und(names)      "A, B und C"
  #   tage(days)      "werktags", "jeden Tag", "am Wochenende",
  #                   "montags und mittwochs" (weekdays as `mon`…`sun`)
  #   timer_choices(items)  "Du hast 2 Timer: einen 5 Minuten Timer und
  #                   einen Nudel-Timer."
  #   uhrzeit(dt)     "7 Uhr", "13:30 Uhr"
  #   zeitpunkt(iso)  "heute um 13 Uhr", "morgen um 7:30 Uhr",
  #                   "am Samstag um 9 Uhr", "am 3.11. um 9 Uhr"
  #   datum(iso)      "heute", "morgen", "gestern", "am Samstag" (the coming
  #                   or the last), "am 3.11."; a
  #                   naive one ("2026-11-15T00:00:00") is a local date
  #   wecker_choices(items)      "Du hast 2 Wecker: morgen um 7 Uhr und
  #                              am Samstag um 8:30 Uhr."
  #   erinnerung_choices(items)  "Du hast 2 Erinnerungen: an Zahnarzt und an
  #                              Blumen gießen."
  #   erinnerungen(items, places) "Hier ist deine Erinnerung: Zahnarzt in 30 Minuten.
  #                              Ort: Praxis." for one, "Hier sind 3 Erinnerungen für
  #                              dich: erstens, A; zweitens, B; und drittens, C." for
  #                              several (the lead time and place per item, after its
  #                              label); the place only for items of the calendars in
  #                              `places` (`main`, or a calendar's name)
  #   scheduled_action(item, known)  the name of the scheduled action in an item's
  #                              "Aktion: <name>" line, if the item is of the main
  #                              calendar and the name is in `known`; "" otherwise
  #   aktionen(names)            "Führe geplante Aktion aus: A. Führe geplante
  #                              Aktion aus: B."
  #   wake_playlist(description) the playlist an alarm wakes up to, "" if none
  #   wake_gentle(description)   "1" if the alarm gets louder gently ("Sanft"
  #                              line), "" if it rings at full volume
  # `t` is an item as remembrance's actions and events return it.
  jinja = ''
    {%- macro dauer(sec) -%}
      {%- set t = sec | float(0) | round(0) | int -%}
      {%- if t >= 600 -%}{%- set t = ((t / 60) | round(0) | int) * 60 -%}{%- endif -%}
      {%- set h = t // 3600 -%}{%- set m = (t % 3600) // 60 -%}{%- set s = t % 60 -%}
      {%- set ns = namespace(p=[]) -%}
      {%- if h -%}{%- set ns.p = ns.p + [h ~ (' Stunde' if h == 1 else ' Stunden')] -%}{%- endif -%}
      {%- if m -%}{%- set ns.p = ns.p + [m ~ (' Minute' if m == 1 else ' Minuten')] -%}{%- endif -%}
      {%- if s or not ns.p -%}{%- set ns.p = ns.p + [s ~ (' Sekunde' if s == 1 else ' Sekunden')] -%}{%- endif -%}
      {{- (ns.p[:-1] | join(', ') ~ ' und ' ~ ns.p[-1]) if ns.p | length > 1 else ns.p[0] -}}
    {%- endmacro -%}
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
    {%- macro und(names) -%}
      {{- (names[:-1] | join(', ') ~ ' und ' ~ names[-1]) if names | length > 1 else names[0] -}}
    {%- endmacro -%}
    {%- macro tage(days) -%}
      {%- set namen = {'mon': 'montags', 'tue': 'dienstags', 'wed': 'mittwochs', 'thu': 'donnerstags', 'fri': 'freitags', 'sat': 'samstags', 'sun': 'sonntags'} -%}
      {%- if days | length == 7 -%}jeden Tag
      {%- elif days | length == 5 and 'sat' not in days and 'sun' not in days -%}werktags
      {%- elif days | length == 2 and 'sat' in days and 'sun' in days -%}am Wochenende
      {%- else -%}
        {%- set ns = namespace(n=[]) -%}
        {%- for d in days -%}{%- set ns.n = ns.n + [namen[d]] -%}{%- endfor -%}
        {{- und(ns.n) -}}
      {%- endif -%}
    {%- endmacro -%}
    {%- macro timer_choices(items) -%}
      {%- set ns = namespace(n=[]) -%}
      {%- for t in items -%}{%- set ns.n = ns.n + ['einen ' ~ timer_name(t)] -%}{%- endfor -%}
      Du hast {{ items | length }} Timer: {{ und(ns.n) }}.
    {%- endmacro -%}
    {%- macro uhrzeit(dt) -%}
      {{- dt.hour ~ (' Uhr' if dt.minute == 0 else ':' ~ '%02d' | format(dt.minute) ~ ' Uhr') -}}
    {%- endmacro -%}
    {%- macro datum(iso) -%}
      {%- set dt = as_datetime(iso) -%}
      {%- set d = as_local(dt).date() if dt.tzinfo else dt.date() -%}
      {%- set days = (d - now().date()).days -%}
      {%- set wochentage = ['Montag', 'Dienstag', 'Mittwoch', 'Donnerstag', 'Freitag', 'Samstag', 'Sonntag'] -%}
      {%- if days == 0 -%}heute
      {%- elif days == 1 -%}morgen
      {%- elif days == 2 -%}übermorgen
      {%- elif days == -1 -%}gestern
      {%- elif days == -2 -%}vorgestern
      {%- elif 2 < days < 7 or -7 < days < -2 -%}am {{ wochentage[d.weekday()] }}
      {%- else -%}am {{ d.day }}.{{ d.month }}.
      {%- endif -%}
    {%- endmacro -%}
    {%- macro zeitpunkt(iso) -%}
      {%- set dt = as_local(as_datetime(iso)) -%}
      {{- datum(iso) }} um {{ uhrzeit(dt) -}}
    {%- endmacro -%}
    {%- macro wecker_choices(items) -%}
      {%- set ns = namespace(n=[]) -%}
      {%- for i in items -%}{%- set ns.n = ns.n + [zeitpunkt(i.next_ring or i.start)] -%}{%- endfor -%}
      Du hast {{ items | length }} Wecker: {{ und(ns.n) }}.
    {%- endmacro -%}
    {%- macro erinnerung_choices(items) -%}
      Du hast {{ items | length }} Erinnerungen: {{ und(items | map(attribute='label') | map('regex_replace', '^', 'an ') | list) }}.
    {%- endmacro -%}
    {%- macro erinnerungen(items, places) -%}
      {%- macro lead_text(t) -%}
        {%- set lead = t.offset | default(0) | float(0) -%}
        {{- ' in ' ~ dauer(lead) if lead >= 60 else "" -}}
      {%- endmacro -%}
      {%- macro place(t) -%}
        {%- set calendar = 'main' if t.calendar == 'main' else t.calendar_name -%}
        {{- t.location if t.location and calendar in places else "" -}}
      {%- endmacro -%}
      {%- if items | length == 1 -%}
        {%- set t = items[0] -%}
        Hier ist deine Erinnerung: {{ t.label }}{{ lead_text(t) }}.{{ ' Ort: ' ~ place(t) ~ '.' if place(t) else "" }}
      {%- else -%}
        {%- set ordinals = ['erstens', 'zweitens', 'drittens', 'viertens', 'fünftens', 'sechstens', 'siebtens', 'achtens', 'neuntens', 'zehntens'] -%}
        {%- set ns = namespace(parts=[]) -%}
        {%- for t in items -%}
          {%- set ordinal = ordinals[loop.index0] if loop.index0 < 10 else loop.index ~ '.' -%}
          {%- set ns.parts = ns.parts + [ordinal ~ ', ' ~ t.label ~ lead_text(t) ~ (', Ort: ' ~ place(t) if place(t) else "")] -%}
        {%- endfor -%}
        Hier sind {{ items | length }} Erinnerungen für dich: {{ ns.parts[:-1] | join('; ') }}; und {{ ns.parts[-1] }}.
      {%- endif -%}
    {%- endmacro -%}
    {%- macro scheduled_action(item, known) -%}
      {%- set m = (item.description or "") | regex_findall('(?im)^\s*${actionKey}\s*:\s*(.*?)\s*$') -%}
      {{- m[0] if item.kind == 'reminder' and item.calendar == 'main' and m and m[0] in known else "" -}}
    {%- endmacro -%}
    {%- macro aktionen(names) -%}
      {%- for name in names -%}Führe geplante Aktion aus: {{ name }}.{{ ' ' if not loop.last else "" }}{%- endfor -%}
    {%- endmacro -%}
    {%- macro wake_playlist(description) -%}
      {%- set m = (description or "") | regex_findall('(?im)^\s*musik\s*:?\s*(.*?)\s*$') -%}
      {{- (m[0] or "${defaultWakePlaylist}") if m else "" -}}
    {%- endmacro -%}
    {%- macro wake_gentle(description) -%}
      {{- "1" if (description or "") | regex_search('(?im)^\s*sanft\s*$') else "" -}}
    {%- endmacro -%}
  '';

  area = "{{ preferred_area_id | default('') }}";

  everyDay = [
    "mon"
    "tue"
    "wed"
    "thu"
    "fri"
    "sat"
    "sun"
  ];
  dayNames = {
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
      day: repeat [ "${lib.toLower dayNames.${day}}s" "jeden ${dayNames.${day}}" ] [ day ]
    ) everyDay;

  # Up to three repeats: "montags und donnerstags". They never reach Duckling.
  repeatSlots = "{wecker_tag1}[ und {wecker_tag2}[ und {wecker_tag3}]]";
  repeatLists = {
    wecker_tag1.values = dayValues;
    wecker_tag2.values = dayValues;
    wecker_tag3.values = dayValues;
  };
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

  # Step: stop here when `condition` (a template) holds, with
  # `{status: invalid, reason}` as the response the speech reads.
  stopIf = condition: reason: {
    "if" = [
      {
        condition = "template";
        value_template = condition;
      }
    ];
    "then" = [
      {
        variables.r = {
          status = "invalid";
          inherit reason;
        };
      }
      {
        stop = "";
        response_variable = "r";
      }
    ];
  };

  # Steps: Duckling reads `text` (a template) for the dimensions `dims`
  # (`duckling.parse`), its answer in `variable`. Without an answer
  # (Duckling unreachable) the script stops.
  read = variable: dims: text: [
    {
      action = "duckling.parse";
      data = { inherit text dims; };
      response_variable = variable;
      continue_on_error = true;
    }
    (stopIf "{{ ${variable} is not defined }}" "duckling unavailable")
  ];

  # Steps: Duckling reads the stretch of time in `text` (a template) into
  # `wann` (`from`, `to`); the script stops with the reason when it can't.
  readSpan = text: [
    {
      action = "duckling.time";
      data = { inherit text; };
      response_variable = "wann";
      continue_on_error = true;
    }
    (stopIf "{{ wann is not defined }}" "duckling unavailable")
    (stopIf "{{ wann.status != 'ok' }}" "{{ wann.reason }}")
  ];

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

  # Steps: the moment in `text` into `zeit`. A time that is neither a moment
  # nor a day ("morgen früh", "nächste Woche") stops the script.
  readTime =
    text:
    read "duckling" [ "time" ] text
    ++ [
      { variables.zeit = moment "duckling"; }
      (stopIf "{{ zeit is none and duckling.entities | selectattr('dim', 'eq', 'time') | list | count > 0 }}" "vague time")
    ];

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
  callService = service: data: said: [
    { variables.said = said; }
    {
      action = "remembrance.${service}";
      inherit data;
      response_variable = "r";
    }
    { variables.r = "{{ dict(r, **said) }}"; }
    {
      stop = "";
      response_variable = "r";
    }
  ];
}
