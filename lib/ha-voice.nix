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

  # "A, B und C"
  und = ''
    {%- macro und(names) -%}
      {{- (names[:-1] | join(', ') ~ ' und ' ~ names[-1]) if names | length > 1 else names[0] -}}
    {%- endmacro -%}
  '';
  # "1 Minute und 30 Sekunden"; whole minutes from 10 min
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
  # "Montag", of a date or datetime
  wochentag = ''
    {%- macro wochentag(d) -%}
      {{- ${builtins.toJSON weekdays}[d.weekday()] -}}
    {%- endmacro -%}
  '';
  # "März", of a date or datetime
  monat = ''
    {%- macro monat(d) -%}
      {{- ${builtins.toJSON months}[d.month - 1] -}}
    {%- endmacro -%}
  '';
  # "3,5", of a number
  komma = ''
    {%- macro komma(x) -%}
      {{- (x | round(1) | string).replace('.', ',') -}}
    {%- endmacro -%}
  '';
  # "Heute" from "heute", and back
  cap = ''
    {%- macro cap(s) -%}{{ s[:1] | upper ~ s[1:] }}{%- endmacro -%}
  '';
  uncap = ''
    {%- macro uncap(s) -%}{{ s[:1] | lower ~ s[1:] }}{%- endmacro -%}
  '';
  # "7 Uhr", "13:30 Uhr"
  uhrzeit = ''
    {%- macro uhrzeit(dt) -%}
      {{- dt.hour ~ (' Uhr' if dt.minute == 0 else ':' ~ '%02d' | format(dt.minute) ~ ' Uhr') -}}
    {%- endmacro -%}
  '';
  # "heute", "morgen", "gestern", "am Samstag" (the coming or the last),
  # "am 3.11."; a naive ISO string ("2026-11-15T00:00:00") is a local date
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
  # "heute um 13 Uhr", "morgen um 7:30 Uhr", "am Samstag um 9 Uhr", "am 3.11. um 9 Uhr"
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
  # tts_relay plays the sound `title` instead of the speech: a template,
  # "acknowledge" (confirmation) or "silent" (nothing). HA's chat ignores the
  # unknown card type.
  replyEffect =
    title: body:
    body
    // {
      script = (body.script or { }) // {
        card = {
          type = "tts_relay";
          inherit title;
          content = "";
        };
      };
    };

  acknowledgeAction = replyEffect "acknowledge";
  silentAction = replyEffect "silent";

  respond = vars: [ { variables.r = vars; } ] ++ respondWith "r";

  respondWith = name: [
    {
      stop = "";
      response_variable = name;
    }
  ];

  # Step: stop here when `condition` (a template) holds, with
  # `{status: invalid, reason}` as the response the speech reads.
  stopIf = condition: reason: {
    "if" = condition;
    "then" = respond {
      status = "invalid";
      inherit reason;
    };
  };

  # area_slug → media_player target of each satellite's speaker, for the
  # routes of `hass.ttsRelay` whose media_player has an area.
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

  # `expr` (a Jinja expression) is a speaker; the volume tts_relay speaks at
  # on it: the route's, else `hass.voice.ttsVolume`.
  announceVolume =
    config: expr:
    let
      routeVolumes = lib.listToAttrs (
        map (r: lib.nameValuePair r.target r.volume) (lib.filter (r: r.volume != null) config.hass.ttsRelay)
      );
    in
    "{{ ((${builtins.toJSON routeVolumes}.get(${expr}) or ${toString config.hass.voice.ttsVolume}) * 100) | round | int }}";

  # Step: announce the sound `url` on the speaker `target` (a template) at
  # `volume` (a template).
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

  # A sound or speech starts about this long after its action is called:
  # a delay that ends together with a sound is shortened by it.
  playbackStartMs = 50;

  muteAction = entity: muted: [ (muteStep entity muted) ];

  # Steps that set `area_to_target` (see `satelliteAreaToTarget`) and unmute
  # the satellite's speaker. With a `fallback` entity they always unmute.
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

  # Prepends `unmuteSteps` to a voice intent's `script.action` or an HA
  # script's `sequence`.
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

  # A slot list of the numbers `from`–`to` (≤ 100), each as digits and
  # as a German word ("21", "einundzwanzig"), both out as digits:
  # closest_intent scores a spoken "achtzehn" against the list.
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

  # Reading what was said with Duckling (`duckling.parse`, `duckling.time`).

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

  # Answers to something Duckling couldn't read, as Jinja `elif` branches on
  # `res`: the reasons of `duckling.time`, which `lib.ha.remembrance`'s
  # `readTime` and `readRepeatingTime` answer with too.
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
}
