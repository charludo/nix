{ lib, ... }:
let
  r = lib.ha.remembrance;
  inherit (lib.ha) voice;
  inherit (voice) area;
  inherit (r) callService;

  fuerWieLange = "Für wie lange?";

  lists = {
    timer_label.wildcard = true;
    remembrance_text.wildcard = true;
  };

  readTimerName = [
    {
      variables = {
        timer_label = "{{ label | default('') }}";
        timer_duration = "{{ none }}";
      };
    }
    {
      "if" = "{{ timer_label != '' }}";
      "then" = voice.read "name" [ "duration" ] "{{ timer_label }}" ++ [
        { variables.timer_duration = voice.seconds "name"; }
        { variables.timer_label = "{{ timer_label if timer_duration is none else '' }}"; }
      ];
    }
  ];
  whichTimer = [ "[den|die|das] {timer_label:label} [Timer]" ];

  timer = {
    label = "{{ timer_label }}";
    duration = "{{ timer_duration }}";
    inherit area;
  };

  readDuration = voice.read "duckling" [ "duration" ] "{{ text }}" ++ [
    { variables.seconds = voice.seconds "duckling"; }
    (voice.stopIf "{{ seconds is none }}" "no duration")
  ];

  speak = ok: ''
    ${r.jinja}
    {%- set res = action_response -%}
    {%- set t = res['items'][0] if res['items'] else none -%}
    {%- if res.status == 'ok' -%}${ok}
    {%- elif res.status == 'ambiguous' -%}{{ timer_choices(res.candidates) }} Welchen meinst du?
    {%- elif res.status == 'no_match' -%}Diesen Timer gibt es nicht.
    {%- elif res.reason == 'no duration' -%}Ich habe nicht verstanden, um wie viel.
    ${voice.notUnderstood}
    {%- else -%}Das geht bei {{ 'dem ' ~ timer_name(t) if t else 'diesem Timer' }} gerade nicht.
    {%- endif -%}
  '';

  adjust =
    {
      verbs,
      imperatives,
      delta,
      participle,
      set,
    }:
    {
      sentences = [
        "{timer_label:label} Timer um {remembrance_text:text} (${verbs})"
        "Timer um {remembrance_text:text} (${verbs})"
        "(${imperatives}) den {timer_label:label} Timer um {remembrance_text:text}"
        "(${imperatives}) den Timer um {remembrance_text:text}"
      ];
      inherit lists;
      script = {
        action =
          readDuration
          ++ readTimerName
          ++ callService "timer_adjust" (timer // { inherit delta; }) {
            change = "{{ seconds }}";
          };
        speech.text = speak "{{ timer_name(t) }} um {{ dauer(res.change) }} ${participle}, noch {{ dauer(t.remaining) }}.";
        reprompt = r.askWhich set "Welchen Timer meinst du?";
      };
      answers.${set} = [
        {
          sentences = whichTimer;
          command = "${lib.head (lib.splitString "|" imperatives)} den {label} Timer um {text}";
        }
      ];
    };

  askDuration =
    {
      question,
      sentences,
      set,
      command,
    }:
    {
      inherit sentences lists;
      script = {
        speech.text = question;
        reprompt = {
          type = set;
          text = question;
        };
      };
      answers.${set} = [
        {
          sentences = [
            # No "für|auf": an optional pattern reads "Fünf" as "für".
            "{remembrance_text:text}"
          ];
          inherit command;
        }
      ];
    };
in
{
  hass.voice.intents = {
    TimerOhneDauer = askDuration {
      question = fuerWieLange;
      sentences = [
        "(Stelle|Setze|Mach) [einen] Timer"
        "Timer starten"
      ];
      set = "timer_dauer";
      command = "Timer auf {text}";
    };

    TimerStellen = {
      sentences = [
        # "auf|für" required: else any sentence containing "Timer" matches.
        "{timer_label:label} Timer (auf|für) {remembrance_text:text} [starten]"
        # Own line: the generic "{label} Timer" pattern takes "setze" as the name.
        "(Stelle|Setze) [einen] Timer (auf|für) {remembrance_text:text}"
        "Mach [einen] Timer (auf|für) {remembrance_text:text}"
        "Timer (auf|für) {remembrance_text:text} [starten]"
        "{remembrance_text:text} Timer ab jetzt"
        "{remembrance_text:text} Timer"
        "{remembrance_text:text} ab jetzt"
      ];
      continuations = [
        {
          sentences = [
            "{remembrance_text:dauer}"
            "noch einen {remembrance_text:dauer}"
            "noch einen Timer {remembrance_text:dauer}"
          ];
          command = "Timer auf {dauer}";
        }
      ];
      inherit lists;
      script = {
        action =
          readDuration
          ++ callService "timer_start" {
            duration = "{{ seconds }}";
            label = "{{ label | default('') }}";
            inherit area;
          } { };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- set t = res['items'][0] if res['items'] else none -%}
          {%- if res.status == 'ok' -%}
            {{ timer_name(t) }}{{ ' auf ' ~ dauer(t.duration) if t.label else "" }} - ab jetzt.
          {%- elif res.reason == 'no duration' -%}${fuerWieLange}
          ${voice.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
        reprompt = r.askIf "timer_stellen_dauer" "no duration" fuerWieLange;
      };
      answers.timer_stellen_dauer = [
        {
          sentences = [ "{remembrance_text:dauer}" ];
          command = "Timer auf {dauer}";
        }
      ];
    };

    TimerVerlaengern = adjust {
      verbs = "verlängern";
      imperatives = "Verlängere";
      delta = "{{ seconds }}";
      participle = "verlängert";
      set = "timer_verlaengern";
    };
    TimerVerkuerzen = adjust {
      verbs = "verkürzen|reduzieren";
      imperatives = "Verkürze|Reduziere";
      delta = "{{ -seconds }}";
      participle = "verkürzt";
      set = "timer_verkuerzen";
    };

    TimerVerlaengernOhneMenge = askDuration {
      question = "Um wie viel?";
      sentences = [
        "(Verlängere|Verlänger) den Timer"
        "(Verlängere|Verlänger) den {timer_label:label} Timer"
        "Timer verlängern"
        "{timer_label:label} Timer verlängern"
      ];
      set = "timer_verlaengern_menge";
      command = "Verlängere den {label?} Timer um {text}";
    };
    TimerVerkuerzenOhneMenge = askDuration {
      question = "Um wie viel?";
      sentences = [
        "(Verkürze|Verkürz) den Timer"
        "(Verkürze|Verkürz) den {timer_label:label} Timer"
        "Timer verkürzen"
        "{timer_label:label} Timer verkürzen"
      ];
      set = "timer_verkuerzen_menge";
      command = "Verkürze den {label?} Timer um {text}";
    };

    TimerLoeschen = {
      sentences = [
        "{timer_label:label} Timer (löschen|abbrechen|beenden)"
        "Timer (löschen|abbrechen|beenden)"
      ];
      inherit lists;
      script = {
        action = readTimerName ++ callService "timer_cancel" timer { };
        speech.text = speak "{{ timer_name(t) }} gelöscht.";
        reprompt = r.askWhich "timer_loeschen" "Welchen Timer meinst du?";
      };
      answers.timer_loeschen = [
        {
          sentences = whichTimer;
          command = "{label} Timer löschen";
        }
      ];
    };

    TimerAlleLoeschen = {
      sentences = [ "Alle Timer (löschen|abbrechen|beenden)" ];
      script = {
        action = callService "timer_cancel" { all = true; } { };
        speech.text = ''
          {%- set n = action_response['items'] | length -%}
          {{ 'Es läuft kein Timer.' if n == 0 else ('Timer gelöscht.' if n == 1 else 'Alle ' ~ n ~ ' Timer gelöscht.') }}
        '';
      };
    };

    TimerRestzeit = {
      sentences = [
        "Wie lang[e] noch auf dem {timer_label:label} Timer"
        "Wann geht der {timer_label:label} Timer"
        "Wie lang[e] (ist|läuft) [noch] der {timer_label:label} Timer [noch]"
        "Wie lang[e] noch"
        "Wann geht [mein|der] Timer"
        # Explicit: "{text} Timer" in TimerStellen would take these.
        "Wie lang[e] (ist|läuft) [noch] (mein|der) Timer"
        "Wie lang[e] läuft (mein|der) Timer noch"
        "Wie lang[e] geht (mein|der) Timer [noch]"
      ];
      inherit lists;
      script = {
        action = readTimerName ++ callService "query" ({ kind = "timer"; } // timer) { };
        speech.text = ''
          ${r.jinja}
          {%- set res = action_response -%}
          {%- set items = res['items'] | default([]) | rejectattr('state', 'eq', 'ringing') | list -%}
          {%- if res.status == 'ok' and not items -%}Es läuft kein Timer.
          {%- elif res.status == 'ok' -%}
            {%- for t in items -%}
              {{ timer_name(t) }}: {{ 'pausiert, ' if t.state == 'paused' else "" }}noch {{ dauer(t.remaining) }}.{{ ' ' if not loop.last }}
            {%- endfor -%}
          ${voice.notUnderstood}
          {%- else -%}Das hat nicht geklappt.
          {%- endif -%}
        '';
      };
    };
  };
}
