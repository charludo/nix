{ lib }:
let
  # `title` is the sound tts_relay plays instead of the speech; HA's chat
  # ignores the unknown card type.
  mkEffect =
    name: body:
    body
    // {
      script = (body.script or { }) // {
        card = {
          type = "tts_relay";
          title = name;
          content = "";
        };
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
        ) (config.hass.ttsRelay or [ ])
      )
    );

  muteStep = entity: muted: {
    action = "media_player.volume_mute";
    target.entity_id = entity;
    data.is_volume_muted = muted;
  };
in
{
  inherit satelliteAreaToTarget;

  # tts_relay plays this sound instead of the speech (confirmations).
  acknowledgeAction = mkEffect "acknowledge";

  # tts_relay plays nothing (the action itself is audible feedback).
  silentAction = mkEffect "silent";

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

  muteAction = entity: muted: [ (muteStep entity muted) ];

  # Prepends steps that set `area_to_target` (see `satelliteAreaToTarget`) and
  # unmute the satellite's speaker, to a voice intent's `script.action` or an
  # HA script's `sequence`. With a `fallback` entity it always unmutes.
  unmuteSatellite =
    {
      config,
      fallback ? null,
    }:
    body:
    let
      unmute =
        if fallback == null then
          {
            "if" = [
              {
                condition = "template";
                value_template = ''{{ area_to_target.get(preferred_area_id | default("")) is not none }}'';
              }
            ];
            "then" = [ (muteStep "{{ area_to_target[preferred_area_id] }}" false) ];
          }
        else
          muteStep ''{{ area_to_target.get(preferred_area_id | default("")) or "${fallback}" }}'' false;
      steps = [
        { variables.area_to_target = satelliteAreaToTarget config; }
        unmute
      ];
    in
    if body ? sequence then
      body // { sequence = steps ++ body.sequence; }
    else
      body
      // {
        script = (body.script or { }) // {
          action = steps ++ ((body.script or { }).action or [ ]);
        };
      };
}
