{ config, lib, ... }:
let
  r = lib.ha.remembrance;
  collections = lib.attrValues config.hass.wasteCollection.collections;

  latest = lib.last (lib.sort (a: b: a < b) (map (c: c.until) collections));

  wird = c: if c.plural then "werden" else "wird";

  # Bags go out the evening before: a day is a Mülltag for a collection that is
  # on it (abgeholt) or on the next day (muss raus). Entries with `raus` are
  # shown on the day before their `d`.
  jinjaCollection =
    c:
    "{'slug': '${c.slug}', 'sensor': '${c.sensor}', 'calendar': '${c.calendar}', "
    + "'until': '${c.until}', "
    + "'subj': '${c.subject}', 'muss': '${if c.plural then "müssen" else "muss"}', "
    + "'wird': '${wird c}'}";

  jinjaCollections = "[${lib.concatMapStringsSep ", " jinjaCollection collections}]";

  # Defines `e`: known collections sorted by date, each with `d` (date) and `n`
  # (days from today), plus the macros used to phrase them.
  prelude = ''
    {%- macro wann(d) -%}
      {%- set n = (d - now().date()).days -%}
      {%- set wd = ['Montag','Dienstag','Mittwoch','Donnerstag','Freitag','Samstag','Sonntag'][d.weekday()] -%}
      {%- if n == 0 -%}heute
      {%- elif n == 1 -%}morgen
      {%- elif n < 7 -%}am {{ wd }}
      {%- else -%}am {{ wd }}, den {{ d.day }}. {{ ['Januar','Februar','März','April','Mai','Juni','Juli','August','September','Oktober','November','Dezember'][d.month - 1] }}
      {%- endif -%}
    {%- endmacro -%}
    {#- "der Restmüll muss heute raus" / "Papier und Plastik werden am Montag abgeholt" -#}
    {%- macro status(x) -%}
      {%- if x.raus -%}{{ x.subj }} {{ x.muss }} {{ wann(x.d - timedelta(days=1)) }} raus
      {%- else -%}{{ x.subj }} {{ x.wird }} {{ wann(x.d) }} abgeholt
      {%- endif -%}
    {%- endmacro -%}
    {#- Verb-second form after "Allerdings": "muss heute der Restmüll raus" -#}
    {%- macro statusInv(x) -%}
      {%- if x.raus -%}{{ x.muss }} heute {{ x.subj }} raus
      {%- else -%}{{ x.wird }} heute {{ x.subj }} abgeholt
      {%- endif -%}
    {%- endmacro -%}
    {%- macro statuses(xs, inv=false) -%}
      {%- set ns = namespace(s=[]) -%}
      {%- for x in xs -%}
        {%- set ns.s = ns.s + [statusInv(x) if inv else status(x)] -%}
      {%- endfor -%}
      {{- ns.s | join(', ') -}}
    {%- endmacro -%}
    {%- macro cap(s) -%}{{ s[:1] | upper }}{{ s[1:] }}{%- endmacro -%}
    {%- set ns = namespace(e=[]) -%}
    {%- for c in ${jinjaCollections} -%}
      {%- set d = strptime(states(c.sensor), '%Y-%m-%d', none) -%}
      {%- if d is not none -%}
        {%- set n = (d.date() - now().date()).days -%}
        {%- set ns.e = ns.e + [dict(c, d=d.date(), n=n, raus=n == 1)] -%}
      {%- endif -%}
    {%- endfor -%}
    {%- set e = ns.e | sort(attribute='d') -%}
    {%- set soon = e | selectattr('n', 'le', 1) | list -%}
  '';

  outdated = "Ich kenne keine Abholtermine mehr, der Müllkalender muss aktualisiert werden.";
  missing = "Ich finde den Müllkalender nicht, die Einrichtung muss geprüft werden.";

  # One sentence per name of the collection: closest_intent expands each
  # pattern into at most 16 forms, and with all names in one pattern most of
  # them were cut off.
  perAlias = c: patterns: lib.concatMap (alias: map (p: p alias) patterns) c.aliases;

  continuations = [
    {
      sentences = [ "{muell_wann:zeit}" ];
      command = "Ist {zeit} Müll";
    }
  ]
  ++ map (c: {
    sentences = perAlias c [ (a: "[der |die |das ]${a}") ];
    command = "Wann ist ${lib.head c.aliases}";
  }) collections;

  # "Ist [am 3. Januar|morgen|heute] Müll": what was said is read by Duckling,
  # the collections' calendars say what is collected then.
  lists.muell_wann.wildcard = true;

  readDays = r.readSpan "{{ text }}" ++ [
    {
      variables = {
        von = "{{ as_datetime(wann['from']).date().isoformat() }}";
        bis = "{{ (as_datetime(wann['to']) - timedelta(seconds=1)).date().isoformat() }}";
      };
    }
    {
      variables = {
        heute = "{{ von == bis and von == now().date().isoformat() }}";
        kalender = { };
      };
    }
    {
      "if" = "{{ not heute }}";
      "then" = [
        {
          action = "calendar.get_events";
          target.entity_id = map (c: c.calendar) collections;
          data = {
            start_date_time = "{{ wann['from'] }}";
            end_date_time = "{{ (as_datetime(wann['to']) + timedelta(days=1)).isoformat() }}";
          };
          response_variable = "kalender";
        }
      ];
    }
    {
      variables.r = {
        status = "ok";
        von = "{{ von }}";
        bis = "{{ bis }}";
        heute = "{{ heute }}";
        kalender = "{{ kalender }}";
      };
    }
    {
      stop = "";
      response_variable = "r";
    }
  ];

  # Defines `von`/`bis` (first and last day asked for), `heute` (just today,
  # answered from the sensors), `fehlt` (a collection's calendar is not there),
  # `noetig` (last day a calendar has to know to rule out a collection) and
  # `days`, shaped like `e`: the collections on the days of the range that are
  # still to come. A single day also gets the collections of the next day, as
  # `raus`; a longer range lists the collection dates only. A calendar lists
  # the end day too, hence the filter.
  inRange = ''
    {%- set von = as_datetime(res.von).date() -%}
    {%- set bis = as_datetime(res.bis).date() -%}
    {%- set heute = res.heute -%}
    {%- set noetig = (bis + timedelta(days=1) if von == bis else bis).isoformat() -%}
    {%- set treffer = namespace(days=[], fehlt=false) -%}
    {%- for c in ${jinjaCollections} -%}
      {%- if not heute and c.calendar not in res.kalender -%}
        {%- set treffer.fehlt = true -%}
      {%- endif -%}
      {%- for ev in res.kalender.get(c.calendar, {}).get('events', []) -%}
        {%- set d = as_datetime(ev.start).date() -%}
        {%- set n = (d - now().date()).days -%}
        {%- if von <= d <= bis and n >= 0 -%}
          {%- set treffer.days = treffer.days + [dict(c, d=d, n=n, raus=false)] -%}
        {%- elif von == bis and d == bis + timedelta(days=1) -%}
          {%- set treffer.days = treffer.days + [dict(c, d=d, n=n, raus=true)] -%}
        {%- endif -%}
      {%- endfor -%}
    {%- endfor -%}
    {%- set fehlt = treffer.fehlt -%}
    {%- set days = treffer.days | sort(attribute='d') -%}
    {%- set zeitraum = wann(von) if von == bis else 'in diesem Zeitraum' -%}
  '';

  speak =
    body:
    prelude
    + ''
      {%- set res = action_response -%}
      {%- if res.status == 'ok' -%}
        ${inRange}
        {% if fehlt %}
          ${missing}
        {% else %}
          ${body}
        {% endif %}
      ${r.notUnderstood}
      {%- else -%}Das hat nicht geklappt.
      {%- endif -%}
    '';

  perCollection =
    c:
    let
      mine = "e | selectattr('slug', 'eq', '${c.slug}') | first";
      others = "soon | rejectattr('slug', 'eq', '${c.slug}') | list";
    in
    {
      "MuellWann_${c.slug}" = {
        sentences = perAlias c [
          (a: "Wann (muss|kommt) [der |die |das ]${a}[ raus]")
          (a: "Wann wird [der |die |das ]${a} abgeholt")
          (a: "Wann ist [der |die |das ]${a}")
        ];
        inherit continuations;
        script.speech.text = prelude + ''
          {% set x = ${mine} %}
          {% if x is defined %}{{ cap(status(x)) }}.{% else %}${outdated}{% endif %}
        '';
      };

      "MuellAm_${c.slug}" = {
        sentences = perAlias c [
          (a: "Ist {muell_wann:text} [der |die |das ]${a}")
          (a: "(Kommt|Muss) {muell_wann:text} [der |die |das ]${a}[ raus]")
          (a: "Muss [der |die |das ]${a} {muell_wann:text} raus")
          (a: "Wird {muell_wann:text} [der |die |das ]${a} abgeholt")
        ];
        inherit continuations;
        inherit lists;
        script = {
          action = readDays;
          speech.text = speak ''
            {% if heute %}
              {% set x = ${mine} %}
              {% set others = ${others} %}
              {% if x is not defined %}
                ${outdated}
              {% elif x.n <= 1 %}
                Ja, {{ status(x) }}.
              {% else %}
                Nein, {{ x.subj }} {{ x.wird }} erst {{ wann(x.d) }} abgeholt.
                {% if others %}Allerdings {{ statuses(others, inv=true) }}.{% endif %}
              {% endif %}
            {% elif bis < now().date() %}
              Das ist schon vorbei.
            {% else %}
              {% set hier = days | selectattr('slug', 'eq', '${c.slug}') | list %}
              {% if hier %}
                Ja, {{ statuses(hier) }}.
              {% elif noetig > '${c.until}' %}
                ${outdated}
              {% else %}
                Nein, {{ zeitraum }} ${wird c} ${c.subject} nicht abgeholt.
              {% endif %}
            {% endif %}
          '';
        };
      };
    };
in
{
  hass.voice.intents = lib.mkMerge (
    [
      {
        MuellWann = {
          sentences = [
            "Wann muss [der ]Müll raus"
            "Wann wird [der ]Müll abgeholt"
            "Wann (kommt|ist) [die ]Müllabfuhr"
            "Wann ist [der nächste ]Müll[tag]"
          ];
          inherit continuations;
          script.speech.text = prelude + ''
            {% if e %}{{ cap(statuses(e)) }}.{% else %}${outdated}{% endif %}
          '';
        };

        MuellAm = {
          sentences = [
            "Ist {muell_wann:text} Müll[abfuhr|tag]"
            "(Kommt|Ist) {muell_wann:text} [die ]Müllabfuhr"
            "Muss {muell_wann:text} [der ]Müll raus"
            "Wird {muell_wann:text} [der ]Müll abgeholt"
          ];
          inherit continuations;
          inherit lists;
          script = {
            action = readDays;
            speech.text = speak ''
              {% if heute %}
                {% if soon %}
                  Ja, {{ statuses(soon) }}.
                {% elif e %}
                  Nein. {{ cap(e[0].subj) }} {{ e[0].wird }} das nächste Mal {{ wann(e[0].d) }} abgeholt{% if e[1:] %}, {{ statuses(e[1:]) }}{% endif %}.
                {% else %}
                  ${outdated}
                {% endif %}
              {% elif bis < now().date() %}
                Das ist schon vorbei.
              {% elif days %}
                Ja, {{ statuses(days) }}.
              {% elif noetig > '${latest}' %}
                ${outdated}
              {% else %}
                Nein, {{ zeitraum }} ist kein Müll.
              {% endif %}
            '';
          };
        };
      }
    ]
    ++ map perCollection collections
  );
}
