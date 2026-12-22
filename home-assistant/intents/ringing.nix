{ config, lib, ... }:
let
  r = lib.ha.remembrance;
  inherit (lib.ha) voice;
  inherit (voice) area acknowledgeAction;
  inherit (r) callService;
  e = config.hass.entities;

  wieLange = "Wie lange?";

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
          voice.read "duckling" [ "time" "duration" ] "{{ text }}"
          ++ [
            {
              variables = {
                delay = voice.seconds "duckling";
                zeit = voice.moment "duckling";
              };
            }
            (voice.stopIf "{{ delay is none and zeit is none }}" "no time")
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
          {%- elif res.reason == 'no time' -%}${wieLange}
          ${voice.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
        reprompt = r.askIf set "no time" wieLange;
      };
    };
in
{
  hass.voice.intents = {
    Stopp = acknowledgeAction {
      sentences = [
        "Stopp"
        "Stop"
        "Ist gut"
        "(Timer|Wecker) aus"
        # Explicit: else "Wecker {text}" sets an alarm.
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
            response_variable = "dismissed";
          }
          {
            action = "script.turn_off";
            target.entity_id = [
              e.script.remembrance_ring
              e.script.remembrance_ring_speaker
            ];
          }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ dismissed.status == 'ok' and dismissed['items'] | length > 0 }}";
              }
            ];
            "then" = [
              {
                action = "tts_relay.stop";
                data = {
                  entity_id = map (s: s.sonos) config.hass.speakers;
                  announcements_only = true;
                };
              }
            ];
            "else" = [
              # Music Assistant's players: stopping the Sonos alone may only pause.
              {
                action = "media_player.media_stop";
                target.entity_id = map (s: s.player) config.hass.speakers;
                continue_on_error = true;
              }
              {
                action = "tts_relay.stop";
                data.entity_id = map (s: s.sonos) config.hass.speakers;
              }
            ];
          }
        ];
        speech.text = "OK.";
      };
    };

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
