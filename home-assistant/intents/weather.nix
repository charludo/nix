{ config, lib, ... }:
let
  inherit (lib.ha) remembrance;
  e = config.hass.entities;
  s = e.sensor;
  w = e.weather.zuhause_forecast;
  local = s.wetterstation;

  num = expr: "{{ ((${expr}) | float(0) | round(1) | string).replace('.', ',') }}";
  pct = expr: "{{ (${expr}) | float(0) | round(0) | int }}";

  cond =
    expr:
    "{{ {'sunny':'sonnig','clear-night':'klar','cloudy':'bewölkt','partlycloudy':'teilweise bewölkt','rainy':'regnerisch','pouring':'stark regnerisch','lightning':'gewittrig','lightning-rainy':'gewittrig mit Regen','snowy':'schneit','snowy-rainy':'Schneeregen','fog':'neblig','hail':'Hagel','windy':'windig','windy-variant':'windig','exceptional':'außergewöhnlich'}.get(${expr}, ${expr}) }}";

  weekday =
    expr:
    "{{ ['Montag','Dienstag','Mittwoch','Donnerstag','Freitag','Samstag','Sonntag'][as_local(as_datetime(${expr})).weekday()] }}";

  # When a question is about ("morgen", "heute Morgen um 4", "am
  # Wochenende", "heute Nacht"), read by Duckling (`duckling.time`), about
  # the past for the questions in the past tense ("um 4" at 14:00 is then
  # 4:00, not 16:00). Unsaid: today. Now ("jetzt", "gerade") or no time in
  # it (the wildcard also takes "Wie ist das Wetter? Oh fuck."): what the
  # sensors measure now.
  wannSlot.wann.wildcard = true;

  # Duckling reads "heute Nacht" as the coming night, so in the past tense
  # the last one is meant. Its nights end at 9:00, so before that "letzte
  # Nacht" is the one before the night still going on: "heute Nacht" then,
  # which in the past tense is the latest night that has begun, and "vorletzte
  # Nacht" is Duckling's "letzte". Without an answer (Duckling unreachable)
  # the variable gets an invalid one, which the speech reports.
  readWann =
    past: variable:
    let
      text = "wann | default('heute', true)";
      pastText = "${text} | regex_replace('(?<![a-z])(heute|letzte) Nacht', 'heute Nacht' if now().hour < 9 else 'letzte Nacht', ignorecase=true) | regex_replace('vorletzte Nacht', 'letzte Nacht' if now().hour < 9 else 'vorletzte Nacht', ignorecase=true)";
    in
    [
      {
        action = "duckling.time";
        data = {
          text = "{{ ${if past then pastText else text} }}";
          inherit past;
        };
        response_variable = variable;
        continue_on_error = true;
      }
      {
        variables.${variable} =
          "{{ ${variable} | default({'status': 'invalid', 'reason': 'duckling unavailable'}) }}";
      }
    ];
  parseWann =
    past:
    readWann past "w"
    ++ [
      {
        variables = {
          geraten = "{{ w.status != 'ok' and w.reason in ['no time', 'vague time'] }}";
          jetzt = ''
            {{ w.status == 'ok'
               and (as_datetime(w['to']) - as_datetime(w['from'])).total_seconds() <= 3600
               and ((as_datetime(w['from']) - now()).total_seconds() | abs) <= 900 }}'';
        };
      }
    ];
  # As the answer starts: what was said ("Heute Nacht war es …").
  wannText = "{%- set W = wann | default('heute', true) | trim -%}{%- set W = W[:1] | upper ~ W[1:] -%}";

  # What the weather station measures, as the recorder's statistics have it
  # (clouds: the forecast entity's; the station has no sensor for them).
  measured = {
    temperature = [ local.temperature ];
    humidity = [ local.humidity ];
    wind = [ local.wind_speed ];
    gust = [ local.gust_speed ];
    rain = [ local.precipitation ];
    clouds = [ s.bewolkung ];
  };
  # The current values the weather entity reports; unknown while the station is silent.
  messung = name: "(state_attr('${w}', '${name}') | float(none))";

  # Each of `types` (hourly, daily) of the weather entity as a variable of that
  # name: its list of forecasts, empty if the entity did not answer.
  getForecasts =
    types:
    lib.concatMap (type: [
      {
        action = "weather.get_forecasts";
        target.entity_id = w;
        data = { inherit type; };
        response_variable = type;
        continue_on_error = true;
      }
      {
        variables.${type} = "{{ (${type} | default({})).get('${w}', {}).get('forecast', []) }}";
      }
    ]) types;

  # The past (what was asked about has begun, and is over unless asked in
  # the past tense: "Wie ist das Wetter heute früh" in the afternoon) from
  # the recorder's statistics: hourly, 5-minute ones for a point in time
  # while they are kept (more overflow the template copying them into the
  # response). A point in time ("um 4") is read as the hour from it (the
  # rain in it). Responds {w, s}; without `s`, {w, hourly, daily} for the
  # speech to forecast from.
  weatherAction =
    past:
    parseWann past
    ++ [
      {
        "if" = [
          {
            condition = "template";
            value_template = ''
              {{ geraten or jetzt or w.status != 'ok' or as_datetime(w['from']) >= now()
                 or (${lib.boolToString (!past)} and as_datetime(w['to']) > now()) }}'';
          }
        ];
        "then" = [
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ w.status == 'ok' and not jetzt }}";
              }
            ];
            "then" = getForecasts [
              "hourly"
              "daily"
            ];
          }
          {
            variables.r = {
              w = "{{ w }}";
              geraten = "{{ geraten }}";
              jetzt = "{{ jetzt }}";
              hourly = "{{ hourly | default([]) }}";
              daily = "{{ daily | default([]) }}";
            };
          }
          {
            stop = "";
            response_variable = "r";
          }
        ];
      }
      {
        variables = {
          von = "{{ as_datetime(w['from']) }}";
          bis = "{{ [[as_datetime(w['to']), as_datetime(w['from']) + timedelta(hours=1)] | max, now()] | min }}";
        };
      }
      {
        action = "recorder.get_statistics";
        data = {
          start_time = "{{ von }}";
          end_time = "{{ bis }}";
          statistic_ids = lib.unique (lib.concatLists (lib.attrValues measured));
          period = "{{ '5minute' if as_datetime(von) > now() - timedelta(days=9) and as_datetime(bis) - as_datetime(von) <= timedelta(hours=2) else 'hour' }}";
          types = [
            "min"
            "max"
            "mean"
            "change"
          ];
        };
        response_variable = "s";
      }
      {
        variables.r = {
          w = "{{ w }}";
          geraten = "{{ geraten }}";
          jetzt = "{{ jetzt }}";
          s = "{{ s.statistics }}";
        };
      }
      {
        stop = "";
        response_variable = "r";
      }
    ];

  # Statistics rows of the first of `ids` that has any.
  rowsOf = ids: "(${lib.concatMapStringsSep " or " (id: "S.get('${id}')") ids} or [])";

  # How it was: `aspect` is wetter, temperatur, regen or wind; `temperatur_art`
  # (min / max) says what a temperature question is after.
  pastSpeech = aspect: ''
    {%- set S = r.s -%}
    {%- set T = ${rowsOf measured.temperature} -%}
    {%- set H = ${rowsOf measured.humidity} -%}
    {%- set V = ${rowsOf measured.wind} -%}
    {%- set G = ${rowsOf measured.gust} -%}
    {%- set R = ${rowsOf measured.rain} -%}
    {%- set C = ${rowsOf measured.clouds} -%}
    {%- set regen = R | map(attribute='change') | select('number') | sum -%}
    {%- set means = namespace(t=[], h=[], v=[], c=[]) -%}
    {%- set means.t = T | map(attribute='mean') | select('number') | list -%}
    {%- set means.h = H | map(attribute='mean') | select('number') | list -%}
    {%- set means.v = V | map(attribute='mean') | select('number') | list -%}
    {%- set means.c = C | map(attribute='mean') | select('number') | list -%}
    {%- set boeen = G | map(attribute='max') | select('number') | list -%}
    {%- set ex = namespace(lo=none, lo_at=none, hi=none, hi_at=none) -%}
    {%- for x in T -%}
      {%- if x['min'] is number and (ex.lo is none or x['min'] < ex.lo) -%}{%- set ex.lo = x['min'] -%}{%- set ex.lo_at = x['start'] -%}{%- endif -%}
      {%- if x['max'] is number and (ex.hi is none or x['max'] > ex.hi) -%}{%- set ex.hi = x['max'] -%}{%- set ex.hi_at = x['start'] -%}{%- endif -%}
    {%- endfor -%}
    {%- macro wann_genau(iso, lang) -%}
      {{- zeitpunkt(iso) | replace(' um ', ' gegen ') if lang else 'gegen ' ~ uhrzeit(as_local(as_datetime(iso))) -}}
    {%- endmacro -%}
    {%- if not ${
      {
        regen = "R";
        wind = "means.v";
      }
      .${aspect} or "means.t"
    } -%}
      Dafür habe ich keine Messwerte.
    {%- elif punkt -%}
      ${
        {
          wetter = ''
            {{ W }} waren es ${num "means.t[0]"} Grad
            {%- if means.h %} bei ${pct "means.h[0]"}% Luftfeuchtigkeit{% endif -%}
            {%- if means.c %}, ${pct "means.c[0]"}% Bewölkung{% endif -%}
            {%- if means.v %} und Wind mit ${pct "means.v[0]"} Kilometern pro Stunde{% endif %}.
            {%- if regen > 0 %} In der Stunde fielen ${num "regen"} Millimeter Regen.{% endif -%}
          '';
          temperatur = "{{ W }} waren es ${num "means.t[0]"} Grad.";
          regen = ''
            {%- if regen > 0 -%}{{ W }} fielen in der Stunde ${num "regen"} Millimeter Regen.
            {%- else -%}{{ W }} hat es nicht geregnet.{%- endif -%}
          '';
          wind = ''
            {{ W }} wehte der Wind mit ${pct "means.v[0] if means.v else 0"} Kilometern pro Stunde
            {%- if boeen %}, in Böen bis ${pct "boeen | max"}{% endif %}.
          '';
        }
        .${aspect}
      }
    {%- else -%}
      ${
        {
          wetter = ''
            {{ W }} lag die Temperatur zwischen ${num "ex.lo"} und ${num "ex.hi"} Grad
            {%- if means.c %}, bei durchschnittlich ${pct "means.c | sum / means.c | count"}% Bewölkung{% endif %}.
            {%- if R %} {% if regen > 0 %}Es fielen ${num "regen"} Millimeter Regen{% else %}Es hat nicht geregnet{% endif %}
            {%- if boeen %}, Böen erreichten ${pct "boeen | max"} Kilometer pro Stunde{% endif %}.{% endif -%}
          '';
          temperatur = ''
            {%- if temperatur_art | default("") == 'min' -%}
              Die Tiefsttemperatur {{ W[:1] | lower ~ W[1:] }} war ${num "ex.lo"} Grad {{ wann_genau(ex.lo_at, dauer > 86400) }}.
            {%- elif temperatur_art | default("") == 'max' -%}
              Die Höchsttemperatur {{ W[:1] | lower ~ W[1:] }} war ${num "ex.hi"} Grad {{ wann_genau(ex.hi_at, dauer > 86400) }}.
            {%- else -%}
              {{ W }} lag die Temperatur zwischen ${num "ex.lo"} und ${num "ex.hi"} Grad.
            {%- endif -%}
          '';
          regen = ''
            {%- if regen > 0 -%}{{ W }} fielen ${num "regen"} Millimeter Regen.
            {%- else -%}{{ W }} hat es nicht geregnet.{%- endif -%}
          '';
          wind = ''
            {{ W }} wehte der Wind im Schnitt mit ${pct "(means.v | sum / means.v | count) if means.v else 0"} Kilometern pro Stunde
            {%- if boeen %}, in Böen bis ${pct "boeen | max"}{% endif %}.
          '';
        }
        .${aspect}
      }
    {%- endif -%}
  '';

  # How it will be, from the weather entity's forecasts: a point in time from
  # the hourly forecast nearest to it, a stretch within a day from its hours, a
  # day from the daily forecast, several days day by day.
  futureSpeech = aspect: ''
    {%- set start = [von, now()] | max -%}
    {%- set fc = namespace(m=none, d=999999, f=none, hs=[], ds=[]) -%}
    {%- for x in r.hourly -%}
      {%- set t = as_datetime(x.datetime) -%}
      {%- set d = (t - von).total_seconds() | abs -%}
      {%- if d < fc.d -%}{%- set fc.m = x -%}{%- set fc.d = d -%}{%- endif -%}
      {%- if t < bis and t + timedelta(hours=1) > start -%}{%- set fc.hs = fc.hs + [x] -%}{%- endif -%}
    {%- endfor -%}
    {%- set tag = as_local(von).date() -%}
    {%- set letzter = as_local(bis - timedelta(seconds=1)).date() -%}
    {%- for x in r.daily -%}
      {%- set dd = as_local(as_datetime(x.datetime)).date() -%}
      {%- if dd == tag -%}{%- set fc.f = x -%}{%- endif -%}
      {%- if tag <= dd <= letzter and dd >= now().date() -%}{%- set fc.ds = fc.ds + [x] -%}{%- endif -%}
    {%- endfor -%}
    {#- "um 18 Uhr" as WetterStunde said it, "in drei Stunden" as WetterInZeit. -#}
    {%- set relativ = W | lower is match('in ') -%}
    {%- set zeit = 'Gegen ' ~ as_local(as_datetime(fc.m.datetime)).hour ~ ' Uhr' if relativ and fc.m else 'Um ' ~ uhrzeit(as_local(von)) -%}
    {%- if punkt and fc.m and fc.d <= 5400 -%}{%- set modus = 'stunde' -%}
    {%- elif dauer > 26 * 3600 -%}{%- set modus = 'tage' if fc.ds else 'keine' -%}
    {%- elif grain != 'day' and not punkt and fc.hs -%}{%- set modus = 'stunden' -%}
    {%- elif fc.f -%}{%- set modus = 'tag' -%}
    {%- else -%}{%- set modus = 'keine' -%}
    {%- endif -%}
    {%- if modus == 'stunde' -%}
      {%- set m = fc.m -%}
      ${
        let
          stunde = "{{ zeit }} wird es ${cond "m.condition"} bei ${num "m.temperature"} Grad, Niederschlag ${num "m.precipitation | default(0)"} Millimeter mit ${pct "m.precipitation_probability | default(0)"}% Wahrscheinlichkeit.";
        in
        {
          wetter = stunde;
          temperatur = stunde;
          regen = "{{ zeit }}: ${num "m.precipitation | default(0)"} Millimeter Regen mit ${pct "m.precipitation_probability | default(0)"}% Wahrscheinlichkeit.";
          wind = "{{ zeit }} weht der Wind mit etwa ${num "m.wind_speed | default(0)"} Kilometern pro Stunde.";
        }
        .${aspect}
      }
    {%- elif modus == 'stunden' -%}
      {%- set temps = fc.hs | map(attribute='temperature') | select('number') | list -%}
      {%- set winde = fc.hs | map(attribute='wind_speed') | select('number') | list -%}
      {%- set p = fc.hs | map(attribute='precipitation') | select('number') | sum -%}
      {%- set prob = fc.hs | map(attribute='precipitation_probability') | select('number') | max | default(0) -%}
      {%- set lagen = fc.hs | map(attribute='condition') | list -%}
      {%- set meist = namespace(c=none, n=0) -%}
      {%- for c in lagen | unique -%}
        {%- set n = lagen | select('eq', c) | list | count -%}
        {%- if n > meist.n -%}{%- set meist.c = c -%}{%- set meist.n = n -%}{%- endif -%}
      {%- endfor -%}
      ${
        {
          wetter = "{{ W }} wird es ${cond "meist.c"} mit ${num "temps | max"} Grad und einer Tiefsttemperatur von ${num "temps | min"} Grad. Niederschlag: ${num "p"} Millimeter.";
          temperatur = "{{ W }} werden es bis zu ${num "temps | max"} Grad bei einer Tiefsttemperatur von ${num "temps | min"} Grad.";
          regen = ''
            {%- if p > 0 or prob > 30 -%}{{ W }} sind ${num "p"} Millimeter Regen mit einer Wahrscheinlichkeit von ${pct "prob"}% erwartet.
            {%- else -%}{{ W }} regnet es voraussichtlich nicht.{%- endif -%}
          '';
          wind = "{{ W }} weht der Wind mit etwa ${num "(winde | sum / winde | count) if winde else 0"} Kilometern pro Stunde.";
        }
        .${aspect}
      }
    {%- elif modus == 'tag' -%}
      {%- set f = fc.f -%}
      ${
        let
          # Today as WetterTemperaturMaxHeute said it, other days as WetterMorgen.
          tag = ''
            {%- if tag == now().date() -%}
              {{ W }} werden es bis zu ${num "f.temperature"} Grad bei einer Tiefsttemperatur von ${num "f.templow"} Grad.
            {%- else -%}
              {{ W }} wird es ${cond "f.condition"} mit ${num "f.temperature"} Grad und einer Tiefsttemperatur von ${num "f.templow"} Grad. Niederschlag: ${num "f.precipitation"} Millimeter.
            {%- endif -%}
          '';
        in
        {
          wetter = tag;
          temperatur = tag;
          regen = ''
            {%- set p = f.precipitation | default(0) | float(0) -%}
            {%- set prob = f.precipitation_probability | default(0) | float(0) -%}
            {%- if p > 0 or prob > 30 -%}{{ W }} sind ${num "p"} Millimeter Regen mit einer Wahrscheinlichkeit von ${pct "prob"}% erwartet.
            {%- else -%}{{ W }} regnet es voraussichtlich nicht.{%- endif -%}
          '';
          wind = "{{ W }} weht der Wind mit bis zu ${num "f.wind_speed | default(0)"} Kilometern pro Stunde.";
        }
        .${aspect}
      }
    {%- elif modus == 'tage' -%}
      ${
        {
          wetter = ''
            {% for d in fc.ds -%}
              ${weekday "d.datetime"}: ${cond "d.condition"}, ${num "d.templow"} bis ${num "d.temperature"} Grad.
            {% endfor %}
          '';
          temperatur = ''
            {% for d in fc.ds -%}
              ${weekday "d.datetime"}: ${num "d.templow"} bis ${num "d.temperature"} Grad.
            {% endfor %}
          '';
          regen = ''
            {%- set nass = fc.ds | selectattr('precipitation', 'gt', 0) | list -%}
            {%- if nass -%}
              {% for d in nass -%}
                ${weekday "d.datetime"}: ${num "d.precipitation"} Millimeter, ${pct "d.precipitation_probability | default(0)"}%.
              {% endfor %}
            {%- else -%}{{ W }} ist kein Regen gemeldet.{%- endif -%}
          '';
          wind = ''
            {% for d in fc.ds -%}
              ${weekday "d.datetime"}: bis zu ${pct "d.wind_speed | default(0)"} Kilometer pro Stunde.
            {% endfor %}
          '';
        }
        .${aspect}
      }
    {%- elif punkt -%}
      Für {{ 'dann' if relativ else uhrzeit(as_local(von)) }} habe ich keine ${
        if aspect == "regen" then "Regenvorhersage" else "Vorhersage"
      }.
    {%- else -%}
      Dafür habe ich keine Vorhersage.
    {%- endif -%}
  '';

  # How it is now, from the weather entity (rain: the station's sensors), in WetterHeute's and
  # WetterWindAktuell's words.
  currentSpeech =
    aspect:
    let
      t = messung "temperature";
      v = messung "wind_speed";
      g = messung "wind_gust_speed";
      f = messung "apparent_temperature";
      aktuell = ''
        {%- if t is none -%}Dafür habe ich keine Messwerte.
        {%- else -%}Aktuell ist es ${cond "states('${w}')"} bei ${num "t"} Grad
        {%- if gefuehlt is not none %}, gefühlt ${num "gefuehlt"} Grad{% endif %}.
        {%- endif -%}
      '';
    in
    ''
      {%- set t = ${t} -%}{%- set v = ${v} -%}{%- set g = ${g} -%}{%- set gefuehlt = ${f} -%}
      {%- set rate = states('${s.rain_rate}') | float(0) -%}
      {%- set regen = is_state('${e.binary_sensor.wetterstation.moisture}', 'on') or rate > 0 -%}
      ${
        {
          wetter = aktuell;
          temperatur = aktuell;
          regen = ''
            {%- if regen -%}Es regnet gerade{% if rate > 0 %}, ${num "rate"} Millimeter pro Stunde{% endif %}.
            {%- else -%}Es regnet gerade nicht.
            {%- endif -%}
            {%- set acht = states('${s.cumulative_rain_8h}') | float(0) -%}
            {%- if acht > 0 %} In den letzten acht Stunden fielen ${num "acht"} Millimeter.{% endif -%}
          '';
          wind = ''
            {%- if v is none -%}Dafür habe ich keine Messwerte.
            {%- else -%}Aktuell weht der Wind mit ${num "v"} Kilometern pro Stunde, bei Böen bis ${num "g"} km/h.
            {%- endif -%}
          '';
        }
        .${aspect}
      }
    '';

  # "Und morgen?", "Und wie windig?", "Und wird es dann regnen?": a time
  # continues the aspect asked about, an aspect keeps the time asked about
  # (and the tense). After the current-weather intents (`current`) there is
  # no time to keep. Only whole phrases switch the aspect: a bare "Regen"
  # was a better fuzzy match for "morgen" than the time itself.
  aspectCommand =
    past: aspect: art: when:
    lib.trim
      rec {
        now = when == "";
        verb =
          if past then
            "war"
          else if now then
            "ist"
          else
            "wird";
        wetter = "Wie ${verb} das Wetter ${when}";
        temperatur = if past || now then "Wie ${art} ${verb} es ${when}" else "Wie warm wird es ${when}";
        regen =
          if past then
            "Hat es ${when} geregnet"
          else if now then
            "Regnet es"
          else
            "Wird es ${when} regnen";
        wind = "Wie windig ${verb} es ${when}";
      }
      .${aspect};

  switchTo =
    past: aspect:
    {
      wetter = [
        {
          sentences = [
            "[das] Wetter [da|dann]"
            "wie (wird|ist|war) das Wetter [da|dann]"
          ];
        }
      ];
      temperatur = [
        {
          sentences = [
            "wie {temperatur_art} [wird|ist|war] [es]"
            "wie {temperatur_art} (wird|ist|war) es (da|dann)"
          ];
          art = "{temperatur_art}";
        }
        { sentences = [ "die Temperatur" ]; }
      ];
      regen = [
        {
          sentences =
            (
              if past then
                [ "hat es [da|dann|auch] geregnet" ]
              else
                [
                  "(wird|gibt) es [da|dann|auch] (regnen|Regen)"
                  "(wird|gibt) es [dann|auch] noch (regnen|Regen)"
                ]
            )
            ++ [
              "regnet es [da|dann|auch|noch]"
              "der Regen"
            ];
        }
      ];
      wind = [
        {
          sentences = [
            "wie windig [wird|ist|war] [es]"
            "wie windig (wird|ist|war) es (da|dann)"
            "der Wind"
          ];
        }
      ];
    }
    .${aspect};

  weatherFollowUps =
    {
      aspect,
      past,
      current ? false,
    }:
    [
      {
        sentences = [ "{wann:zeit}" ];
        command = aspectCommand past aspect "{temperatur_art?}" "{zeit}";
      }
    ]
    ++
      lib.concatMap
        (
          other:
          map (s: {
            inherit (s) sentences;
            command = aspectCommand past other (s.art or "warm") (if current then "" else "{wann?}");
          }) (switchTo past other)
        )
        (
          lib.remove aspect [
            "wetter"
            "temperatur"
            "regen"
            "wind"
          ]
        );

  weatherIntent =
    {
      aspect,
      past,
      sentences,
      lists ? { },
    }:
    {
      inherit sentences;
      lists = wannSlot // lists;
      continuations = weatherFollowUps { inherit aspect past; };
      script = {
        action = weatherAction past;
        speech.text = ''
          ${remembrance.jinja}
          ${wannText}
          {%- set r = action_response -%}
          {%- set res = r.w -%}
          {%- if r.geraten or r.jetzt -%}
            ${currentSpeech aspect}
          {%- elif res.status == 'ok' -%}
            {%- set von = as_datetime(res['from']) -%}
            {%- set bis = as_datetime(res['to']) -%}
            {%- set grain = res['grain'] -%}
            {%- set dauer = (bis - von).total_seconds() -%}
            {%- set punkt = dauer <= 3600 -%}
            {%- if r.s is defined -%}
              ${pastSpeech aspect}
            {%- else -%}
              ${futureSpeech aspect}
            {%- endif -%}
          ${remembrance.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
    };

  # Warm or cold: the highest or the lowest temperature.
  temperaturArt.temperatur_art.values = [
    {
      "in" = "warm";
      out = "max";
    }
    {
      "in" = "kalt";
      out = "min";
    }
  ];

  # Sunrise and sunset on any day: the sunrise equation
  # (https://en.wikipedia.org/wiki/Sunrise_equation), within a minute or two
  # of the sun integration's astral; its own times for the days they are on.
  sunJinja = ''
    {%- macro sonne(d, auf) -%}
      {%- set rad = pi / 180 -%}
      {%- set lat = state_attr('zone.home', 'latitude') | float(0) * rad -%}
      {%- set lon = state_attr('zone.home', 'longitude') | float(0) -%}
      {%- set j = (d - as_datetime('2000-01-01').date()).days - lon / 360 -%}
      {%- set m = (357.5291 + 0.98560028 * j) % 360 * rad -%}
      {%- set l = ((m / rad + 1.9148 * sin(m) + 0.02 * sin(2 * m) + 0.0003 * sin(3 * m) + 282.9372) % 360) * rad -%}
      {%- set mittag = 2451545.0 + j + 0.0053 * sin(m) - 0.0069 * sin(2 * l) -%}
      {%- set dekl = asin(sin(l) * sin(23.4397 * rad)) -%}
      {%- set bogen = acos((sin(-0.833 * rad) - sin(lat) * sin(dekl)) / (cos(lat) * cos(dekl))) / rad -%}
      {%- set jd = mittag - bogen / 360 if auf else mittag + bogen / 360 -%}
      {{- as_local(as_datetime((jd - 2440587.5) * 86400)).isoformat() -}}
    {%- endmacro -%}
  '';

  sunIntent =
    {
      rising,
      past,
      sentences,
    }:
    let
      attr = if rising then "next_rising" else "next_setting";
      particle = if rising then "auf" else "unter";
      done = if rising then "aufgegangen" else "untergegangen";
    in
    {
      inherit sentences;
      lists = wannSlot;
      script = {
        action = readWann past "r" ++ [
          {
            stop = "";
            response_variable = "r";
          }
        ];
        speech.text = ''
          ${remembrance.jinja}
          ${sunJinja}
          {%- set res = action_response -%}
          {%- set geraten = res.status != 'ok' and res.reason in ['no time', 'vague time'] -%}
          {%- if res.status == 'ok' or geraten -%}
            {%- set ha = as_local(as_datetime(state_attr('${e.sun.sun}', '${attr}'))) -%}
            {%- if geraten or wann | default("", true) | trim == "" -%}
              {%- set t = ha -%}
            {%- else -%}
              {%- set d = as_local(as_datetime(res['from'])).date() -%}
              {%- set t = ha if ha.date() == d else as_datetime(sonne(d, ${lib.boolToString rising})) -%}
            {%- endif -%}
            {%- if t > now() -%}
              Die Sonne geht {{ datum(t.isoformat()) }} um {{ t.strftime('%H:%M') }} Uhr ${particle}.
            {%- else -%}
              Die Sonne ist {{ datum(t.isoformat()) }} um {{ t.strftime('%H:%M') }} Uhr ${done}.
            {%- endif -%}
          ${remembrance.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
    };
in
{
  hass.voice.intents = {
    WetterHeute = {
      sentences = [
        "Wie (ist das Wetter|warm ist es|kalt ist es) [heute|draußen|gerade|jetzt|aktuell]"
      ];
      continuations = weatherFollowUps {
        aspect = "wetter";
        past = false;
        current = true;
      };
      script.speech.text = currentSpeech "wetter";
    };

    WetterWoche = {
      sentences = [
        # "ist" and "sieben": "Wie ist das Wetter in den nächsten sieben
        # Tagen?" went to WeckerStellen, "Sieben Tage Wetter?" to a 168-hour
        # timer (Nov 19; "{text} Timer" and "Wecker {text}" take anything).
        "Wie (wird|ist) das Wetter (diese Woche|in den nächsten [sieben|7] Tagen|die nächste Woche)"
        "Wettervorhersage [für die nächsten [sieben|7] Tage]"
        "(Sieben|7) Tage[s] Wetter[vorhersage]"
        "(Sieben|7) Tage[s] Prognose"
        "[Wetter]prognose [für die nächsten [sieben|7] Tage]"
      ];
      continuations = weatherFollowUps {
        aspect = "wetter";
        past = false;
        current = true;
      };
      script = {
        action = getForecasts [ "daily" ] ++ [
          {
            variables.r.daily = "{{ daily | default([]) }}";
          }
          {
            stop = "";
            response_variable = "r";
          }
        ];
        speech.text = ''
          {% for d in action_response.daily if as_local(as_datetime(d.datetime)).date() > now().date() -%}
            ${weekday "d.datetime"}: ${cond "d.condition"}, ${num "d.templow"} bis ${num "d.temperature"} Grad.
          {% else -%}
            Dafür habe ich keine Vorhersage.
          {% endfor %}
        '';
      };
    };

    WetterWindAktuell = {
      sentences = [
        "Wie windig ist es [heute|draußen|gerade|jetzt|aktuell]"
      ];
      continuations = weatherFollowUps {
        aspect = "wind";
        past = false;
        current = true;
      };
      script.speech.text = currentSpeech "wind";
    };

    RegenAktuell = {
      sentences = [
        "Regnet es [gerade|jetzt|draußen|noch]"
      ];
      continuations = weatherFollowUps {
        aspect = "regen";
        past = false;
        current = true;
      };
      script.speech.text = currentSpeech "regen";
    };

    # Any time Duckling reads: "morgen", "um 18 Uhr", "in drei Stunden",
    # "am Wochenende", "heute Nacht". ("Wie ist das Wetter in dreieinhalb
    # Stunden" once set an alarm, Nov 17.) Now and without a time: the
    # sensors (WetterHeute, WetterWindAktuell, RegenAktuell), but "Wie wird
    # das Wetter": today's forecast.
    Wetter = weatherIntent {
      aspect = "wetter";
      past = false;
      sentences = [
        "Wie (wird|ist) das Wetter {wann}"
        "Wie wird das Wetter"
      ];
    };

    WetterTemperatur = weatherIntent {
      aspect = "temperatur";
      past = false;
      lists = temperaturArt;
      sentences = [
        "Wie {temperatur_art} wird es [{wann}]"
        # Not the list: a time after a list slot at the end is lost to the
        # variant without it (closest_intent scores both the same).
        "Was ist die (Höchsttemperatur|Tiefsttemperatur) [{wann}]"
      ];
    };

    WetterRegen = weatherIntent {
      aspect = "regen";
      past = false;
      sentences = [
        # Also without the slot: STT's "Wird es heute reden?", "Ist es heute
        # Reden?" fit these better.
        "(Wird|Gibt) es heute [noch] (regnen|Regen)"
        "Regnet es heute [noch]"
        "(Wird|Gibt) es [{wann}] [noch] (regnen|Regen)"
        "Regnet es {wann} [noch]"
      ];
    };

    WetterWind = weatherIntent {
      aspect = "wind";
      past = false;
      sentences = [
        "Wie windig wird es [{wann}]"
        "Wie windig ist es {wann}"
      ];
    };

    # From the weather station's history: "Wie war das Wetter heute Morgen
    # um 4 Uhr", "Wie kalt war es heute Nacht" (the lowest temperature).
    WetterWar = weatherIntent {
      aspect = "wetter";
      past = true;
      sentences = [
        "Wie war das Wetter [{wann}]"
      ];
    };

    WetterTemperaturWar = weatherIntent {
      aspect = "temperatur";
      past = true;
      lists = temperaturArt;
      sentences = [
        "Wie {temperatur_art} war es [{wann}]"
        "Was war die (Höchsttemperatur|Tiefsttemperatur) [{wann}]"
      ];
    };

    WetterRegenWar = weatherIntent {
      aspect = "regen";
      past = true;
      sentences = [
        "Hat es [{wann}] geregnet"
        "Wie viel hat es [{wann}] geregnet"
        "Wie viel Regen (gab es|ist) [{wann}] [gefallen]"
      ];
    };

    WetterWindWar = weatherIntent {
      aspect = "wind";
      past = true;
      sentences = [
        "Wie windig war es [{wann}]"
      ];
    };

    # Without a day: the next one ("Wann geht die Sonne auf" in the evening:
    # tomorrow's).
    Sonnenaufgang = sunIntent {
      rising = true;
      past = false;
      sentences = [
        "Wann geht die Sonne [{wann}] auf"
        "Wann ist [{wann}] [der] Sonnenaufgang"
        "Wann ist der Sonnenaufgang {wann}"
      ];
    };

    SonnenaufgangWar = sunIntent {
      rising = true;
      past = true;
      sentences = [
        "Wann ging die Sonne [{wann}] auf"
        "Wann ist die Sonne [{wann}] aufgegangen"
        "Wann war [{wann}] [der] Sonnenaufgang"
      ];
    };

    Sonnenuntergang = sunIntent {
      rising = false;
      past = false;
      sentences = [
        "Wann geht die Sonne [{wann}] unter"
        "Wann ist [{wann}] [der] Sonnenuntergang"
        "Wann ist der Sonnenuntergang {wann}"
      ];
    };

    SonnenuntergangWar = sunIntent {
      rising = false;
      past = true;
      sentences = [
        "Wann ging die Sonne [{wann}] unter"
        "Wann ist die Sonne [{wann}] untergegangen"
        "Wann war [{wann}] [der] Sonnenuntergang"
      ];
    };
  };
}
