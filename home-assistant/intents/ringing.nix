{ config, lib, ... }:
let
  r = lib.ha.remembrance;
  inherit (r) area callService;
  e = config.hass.entities;
  inherit (lib.ha.voice) replyEffect respondWith;

  # Snooze what rings (or rang) of `kind` for the duration said ("10
  # Minuten"), or until the time said ("um 7"); `verb`: "Okay, ich <verb>
  # dich …", `noneText`: the answer when nothing of that kind rang.
  snooze =
    {
      kind,
      verb,
      noneText,
      set,
      command,
      sentences,
    }:
    {
      inherit sentences;
      lists.remembrance_text.wildcard = true;
      answers.${set} = [
        {
          sentences = [ "{remembrance_text:dauer}" ];
          inherit command;
        }
      ];
      script = {
        action =
          r.read "duckling" [ "time" "duration" ] "{{ text }}"
          ++ [
            {
              variables = {
                delay = r.seconds "duckling";
                zeit = r.moment "duckling";
              };
            }
            (r.stopIf "{{ delay is none and zeit is none }}" "no time")
          ]
          ++ callService "snooze" {
            inherit kind area;
            delay = "{{ delay }}";
            at = "{{ zeit.value.value if delay is none else '' }}";
          } { };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- if res.status == 'ok' -%}
            {%- set delay = res.delay | float(0) -%}
            Okay, ich ${verb} dich {{ 'in ' ~ dauer(delay) if delay < 3600 else zeitpunkt(res.at) }} noch mal.
          {%- elif res.reason == 'in_the_past' -%}Dieser Zeitpunkt ist schon vorbei.
          {%- elif res.status == 'no_match' -%}${noneText}
          {%- elif res.reason == 'no time' -%}Wie lange?
          ${r.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
        reprompt = {
          type = set;
          text = "{% if action_response.reason == 'no time' %}Wie lange?{% endif %}";
        };
      };
    };
in
{
  hass.voice.intents = {
    # The one "off", for everything at once: whatever rings (timer,
    # reminder, alarm) is dismissed, a ring round already playing is cut off
    # (else its chime and text play to the end, a few seconds after the
    # "Aus"), playback stops (music, wake-up music too, news), and the
    # speakers go quiet (announcements, TTS). Silent: the quiet is the answer.
    Stopp =
      replyEffect
        "{{ 'acknowledge' if action_response['items'] | default([]) | selectattr('kind', 'eq', 'timer') | list else 'silent' }}"
        {
          sentences = [
            "Stopp"
            "Stop"
            "Ist gut"
            "(Timer|Wecker) aus"
            # "Wecker abbrechen" set an alarm at "abbrechen".
            "Wecker (abbrechen|beenden|stoppen|ausmachen)"
            "Alle Wecker (löschen|abbrechen|beenden|stoppen)"
            "Ruhe"
            "Aus"
            "Out" # Parakeet's "Aus" when it slips into English
            "Sei (still|ruhig)[ jetzt]"
            "[Halt die ](Klappe|Fresse)[ halten]"
          ];
          script = {
            action = [
              {
                action = "remembrance.dismiss";
                data = { inherit area; };
                response_variable = "res";
              }
              {
                action = "script.turn_off";
                target.entity_id = [
                  e.script.remembrance_ring
                  e.script.remembrance_ring_speaker
                ];
              }
              # Playback itself: Music Assistant's players (music, wake-up
              # music), which a stop on the Sonos alone may only pause. News
              # plays on the Sonos, which the silence below stops.
              {
                action = "media_player.media_stop";
                target.entity_id = map (s: s.player) config.hass.speakers;
                continue_on_error = true;
              }
              {
                action = "tts_relay.stop";
                data.entity_id = map (s: s.sonos) config.hass.speakers;
              }
            ]
            ++ respondWith "res";
            speech.text = "OK.";
          };
        };

    # Ring again, by kind (timers don't snooze): what is ringing, else what
    # rang last. When as said, read with Duckling ("10 Minuten", "in 10
    # Minuten", "morgen um 17 Uhr"); the answer says when it rings again.
    WeckerSchlummern = snooze {
      kind = "alarm";
      verb = "wecke";
      noneText = "Gerade hat kein Wecker geklingelt.";
      set = "wecker_schlummern";
      command = "Weck mich in {dauer} noch mal";
      sentences = [
        "[noch] {remembrance_text:text} schlummern"
        "Weck mich in {remembrance_text:text} noch mal"
      ];
    };
    ErinnerungNochMal = snooze {
      kind = "reminder";
      verb = "erinnere";
      noneText = "Gerade gab es keine Erinnerung.";
      set = "erinnerung_schlummern";
      command = "Erinnere mich in {dauer} noch mal";
      sentences = [
        "Erinnere mich {remembrance_text:text} noch mal"
      ];
    };
  };
}
