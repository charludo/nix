{ lib }:
let
  areaExpr = "preferred_area_id | default('')";

  weekdays = [
    "Montag"
    "Dienstag"
    "Mittwoch"
    "Donnerstag"
    "Freitag"
    "Samstag"
    "Sonntag"
  ];
  months = [
    "Januar"
    "Februar"
    "März"
    "April"
    "Mai"
    "Juni"
    "Juli"
    "August"
    "September"
    "Oktober"
    "November"
    "Dezember"
  ];

  und = ''
    {%- macro und(names) -%}
      {{- (names[:-1] | join(', ') ~ ' und ' ~ names[-1]) if names | length > 1 else names[0] -}}
    {%- endmacro -%}
  '';
  dauer = ''
    {%- macro dauer(sec) -%}
      {%- set t = sec | float(0) | round(0) | int -%}
      {%- if t >= 600 -%}{%- set t = ((t / 60) | round(0) | int) * 60 -%}{%- endif -%}
      {%- set h = t // 3600 -%}{%- set m = (t % 3600) // 60 -%}{%- set s = t % 60 -%}
      {%- set ns = namespace(p=[]) -%}
      {%- if h -%}{%- set ns.p = ns.p + [h ~ (' Stunde' if h == 1 else ' Stunden')] -%}{%- endif -%}
      {%- if m -%}{%- set ns.p = ns.p + [m ~ (' Minute' if m == 1 else ' Minuten')] -%}{%- endif -%}
      {%- if s or not ns.p -%}{%- set ns.p = ns.p + [s ~ (' Sekunde' if s == 1 else ' Sekunden')] -%}{%- endif -%}
      {{- und(ns.p) -}}
    {%- endmacro -%}
  '';
  wochentag = ''
    {%- macro wochentag(d) -%}
      {{- ${builtins.toJSON weekdays}[d.weekday()] -}}
    {%- endmacro -%}
  '';
  monat = ''
    {%- macro monat(d) -%}
      {{- ${builtins.toJSON months}[d.month - 1] -}}
    {%- endmacro -%}
  '';
  komma = ''
    {%- macro komma(x) -%}
      {{- (x | round(1) | string).replace('.', ',') -}}
    {%- endmacro -%}
  '';
  cap = ''
    {%- macro cap(s) -%}{{ s[:1] | upper ~ s[1:] }}{%- endmacro -%}
  '';
  uncap = ''
    {%- macro uncap(s) -%}{{ s[:1] | lower ~ s[1:] }}{%- endmacro -%}
  '';
  uhrzeit = ''
    {%- macro uhrzeit(dt) -%}
      {{- dt.hour ~ (' Uhr' if dt.minute == 0 else ':' ~ '%02d' | format(dt.minute) ~ ' Uhr') -}}
    {%- endmacro -%}
  '';
  # A naive ISO string is a local date.
  datum = ''
    {%- macro datum(iso) -%}
      {%- set dt = as_datetime(iso) -%}
      {%- set d = as_local(dt).date() if dt.tzinfo else dt.date() -%}
      {%- set days = (d - now().date()).days -%}
      {%- if days == 0 -%}heute
      {%- elif days == 1 -%}morgen
      {%- elif days == 2 -%}übermorgen
      {%- elif days == -1 -%}gestern
      {%- elif days == -2 -%}vorgestern
      {%- elif 2 < days < 7 or -7 < days < -2 -%}am {{ wochentag(d) }}
      {%- else -%}am {{ d.day }}.{{ d.month }}.
      {%- endif -%}
    {%- endmacro -%}
  '';
  zeitpunkt = ''
    {%- macro zeitpunkt(iso) -%}
      {%- set dt = as_local(as_datetime(iso)) -%}
      {{- datum(iso) }} um {{ uhrzeit(dt) -}}
    {%- endmacro -%}
  '';

  muteStep = entity: muted: {
    action = "media_player.volume_mute";
    target.entity_id = entity;
    data.is_volume_muted = muted;
  };
in
rec {
  # tts_relay plays the card title's sound instead of the reply; an empty title speaks.
  replyEffect =
    {
      answer ? "",
      question ? "",
    }:
    body:
    let
      reprompt = body.script.reprompt.text or null;
    in
    body
    // {
      script = (body.script or { }) // {
        card = {
          type = "tts_relay";
          title =
            if reprompt == null || question == answer then
              answer
            else
              "{%- set frage -%}${reprompt}{%- endset -%}{%- if frage | trim -%}${question}{%- else -%}${answer}{%- endif -%}";
          content = "";
        };
      };
    };

  # Questions stay spoken, so it's clear the satellite listens for an answer.
  acknowledgeAction = replyEffect { answer = "acknowledge"; };
  silentAction = replyEffect { answer = "silent"; };
  acknowledgeAlways = replyEffect {
    answer = "acknowledge";
    question = "acknowledge";
  };

  respond = vars: [ { variables.r = vars; } ] ++ respondWith "r";

  respondWith = name: [
    {
      stop = "";
      response_variable = name;
    }
  ];

  stopIf = condition: reason: {
    "if" = condition;
    "then" = respond {
      status = "invalid";
      inherit reason;
    };
  };

  satelliteAreaToTarget =
    config:
    lib.listToAttrs (
      lib.filter (p: p != null) (
        map (
          r:
          let
            slug = lib.removePrefix "media_player." r.target;
            area = config.hass.devices.media_players.${slug}.area or null;
          in
          if area == null then null else lib.nameValuePair (lib.ha.mkSlug area) r.target
        ) config.hass.ttsRelay
      )
    );

  area = "{{ ${areaExpr} }}";
  hasSatelliteTarget = "{{ area_to_target.get(${areaExpr}) is not none }}";
  satelliteTargetExpr = "area_to_target[${areaExpr}]";
  satelliteTarget = "{{ ${satelliteTargetExpr} }}";
  satelliteTargetOr = fallback: ''{{ area_to_target.get(${areaExpr}) or "${fallback}" }}'';

  announceVolume =
    config: expr:
    let
      routeVolumes = lib.listToAttrs (
        map (r: lib.nameValuePair r.target r.volume) (lib.filter (r: r.volume != null) config.hass.ttsRelay)
      );
    in
    "{{ ((${builtins.toJSON routeVolumes}.get(${expr}) or ${toString config.hass.voice.ttsVolume}) * 100) | round | int }}";

  playSound = target: url: volume: {
    action = "media_player.play_media";
    target.entity_id = target;
    data = {
      announce = true;
      media_content_id = url;
      media_content_type = "music";
      extra.volume = volume;
    };
  };

  # Playback starts this long after its action.
  playbackStartMs = 50;

  muteAction = entity: muted: [ (muteStep entity muted) ];

  unmuteSteps =
    {
      config,
      fallback ? null,
    }:
    [
      { variables.area_to_target = satelliteAreaToTarget config; }
      (
        if fallback == null then
          {
            "if" = hasSatelliteTarget;
            "then" = [ (muteStep satelliteTarget false) ];
          }
        else
          muteStep (satelliteTargetOr fallback) false
      )
    ];

  unmuteSatellite =
    args: body:
    if body ? sequence then
      body // { sequence = unmuteSteps args ++ body.sequence; }
    else
      body
      // {
        script = (body.script or { }) // {
          action = unmuteSteps args ++ ((body.script or { }).action or [ ]);
        };
      };

  inherit weekdays;

  jinja = lib.concatStrings [
    und
    dauer
    wochentag
    monat
    komma
    cap
    uncap
    uhrzeit
    datum
    zeitpunkt
  ];

  # Digits and words both map to digits: closest_intent scores a spoken "achtzehn".
  numberSlotValues =
    from: to:
    let
      ones = [
        "null"
        "eins"
        "zwei"
        "drei"
        "vier"
        "fünf"
        "sechs"
        "sieben"
        "acht"
        "neun"
        "zehn"
        "elf"
        "zwölf"
        "dreizehn"
        "vierzehn"
        "fünfzehn"
        "sechzehn"
        "siebzehn"
        "achtzehn"
        "neunzehn"
      ];
      tens = [
        "zwanzig"
        "dreißig"
        "vierzig"
        "fünfzig"
        "sechzig"
        "siebzig"
        "achtzig"
        "neunzig"
      ];
      word =
        n:
        let
          o = lib.mod n 10;
          t = lib.elemAt tens (n / 10 - 2);
        in
        if n < 20 then
          lib.elemAt ones n
        else if n == 100 then
          "hundert"
        else if o == 0 then
          t
        else
          (if o == 1 then "ein" else lib.elemAt ones o) + "und" + t;
    in
    lib.concatMap (n: [
      {
        "in" = toString n;
        out = toString n;
      }
      {
        "in" = word n;
        out = toString n;
      }
    ]) (lib.range from to);

  readWith = action: variable: data: [
    {
      inherit action data;
      response_variable = variable;
      continue_on_error = true;
    }
    (stopIf "{{ ${variable} is not defined }}" "duckling unavailable")
  ];

  notUnderstood = ''
    {%- elif res.reason == 'vague time' -%}Bitte sag mir eine genaue Uhrzeit.
    {%- elif res.reason == 'no time' -%}Ich habe keine Uhrzeit verstanden.
    {%- elif res.reason == 'duckling unavailable' -%}Ich kann gerade keine Zeitangaben lesen.
  '';

  read =
    variable: dims: text:
    readWith "duckling.parse" variable { inherit text dims; };

  readSpan =
    text:
    readWith "duckling.time" "wann" { inherit text; }
    ++ [ (stopIf "{{ wann.status != 'ok' }}" "{{ wann.reason }}") ];

  seconds =
    d:
    "{{ ${d}.entities | selectattr('dim', 'eq', 'duration') | map(attribute='value.normalized.value') | first | default(none) }}";

  moment =
    d:
    "{{ ${d}.entities | selectattr('dim', 'eq', 'time') | selectattr('value.type', 'eq', 'value') | selectattr('value.grain', 'in', ['day', 'hour', 'minute', 'second']) | first | default(none) }}";
}
