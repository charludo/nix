{ lib, config, ... }:
let
  r = lib.ha.remembrance;
  inherit (r) area callService;
  days = r.repeatDays;
  e = config.hass.entities;
  inherit (config.hass.botty) cleanRoom zones;

  cleanSentences = {
    wohnzimmer = [
      "(Reinige|Sauge|Botty) [im|das|ins] Wohnzimmer"
      "[Botty] Wohnzimmer (reinigen|saugen)"
    ];
    buro = [
      "Reinige [im|das|ins] (Büro|Arbeitszimmer)"
      "Sauge [im|das|ins] (Büro|Arbeitszimmer)"
      "Botty [im|das|ins] (Büro|Arbeitszimmer)"
      "[Botty] (Büro|Arbeitszimmer) (reinigen|saugen)"
    ];
    kueche = [
      "(Reinige|Sauge|Botty) [in der|in die|die] Küche"
      "[Botty] Küche (reinigen|saugen)"
    ];
    sofa = [
      "Reinige [vor|unter|am] [dem] (Fernseher|Sofa)"
      "Sauge [vor|unter|am] [dem] (Fernseher|Sofa)"
      "Botty [vor|unter|am] [dem] (Fernseher|Sofa)"
      "Botty [vorm|vor dem] (Sofa|Fernseher) (reinigen|saugen)"
      "[vorm|vor dem] (Sofa|Fernseher) (reinigen|saugen)"
    ];
  };
in
{
  hass.voice.intents =
    lib.mapAttrs' (
      slug: z:
      lib.nameValuePair "Botty${lib.ha.mkTitleSlug z.id}" {
        sentences = cleanSentences.${slug};
        script = {
          action = cleanRoom.${slug};
          speech.text = "Reinige ${z.name}.";
        };
      }
    ) zones
    // {
      BottyStart = {
        sentences = [
          "(Starte|Beginne) [die |den ]Reinigung[svorgang]"
          "(Reinigung[svorgang]|Botty) starten"
        ];
        script = {
          action = [ { action = e.script.botty_reinigung; } ];
          speech.text = "Starte Reinigung.";
        };
      };

      BottyEnde = {
        sentences = [
          "(Beende|Stoppe) [die |den ]Reinigung[svorgang]"
          "(Reinigung[svorgang]|Botty) (beenden|stoppen)"
          "Botty ([zurück ]nach Hause|zur Basis|stoppen|anhalten)"
        ];
        script = {
          action = [ { action = e.script.botty_zurueckkehren; } ];
          speech.text = "Reinigung beendet.";
        };
      };

      # "Lass Botty werktags um 11 Uhr das Wohnzimmer reinigen", "Lass Botty
      # morgen um 9 die Küche reinigen": a reminder whose description names the
      # action (`hass.scheduledActions`); the automation for it runs when the
      # reminder rings. Repeating with days, else once.
      AktionPlanen = {
        sentences = [
          "Lass Botty {remembrance_text:text} {botty_aktion} (reinigen|saugen)"
          "Lass Botty ${r.repeatSlots} {remembrance_text:text} {botty_aktion} (reinigen|saugen)"
        ];
        lists = r.repeatLists // {
          remembrance_text.wildcard = true;
          botty_aktion.values = lib.concatMap (
            action:
            map (said: {
              "in" = said;
              out = action.name;
            }) action.said
          ) (lib.attrValues config.hass.scheduledActions);
        };
        script = {
          action = [
            { variables = { inherit days; }; }
          ]
          ++ r.readTime "{{ text }}"
          ++ [ (r.stopIf "{{ zeit is none }}" "no time") ]
          ++ r.readClock
          ++ [ (r.stopIf "{{ time == '' }}" "vague time") ]
          ++ callService "reminder_create" {
            label = "{{ botty_aktion }}";
            at = "{{ date ~ ' ' ~ time }}";
            days = "{{ days }}";
            description = "${r.actionKey}: {{ botty_aktion }}";
            inherit area;
          } { inherit days; };
          speech.text = ''
            ${r.jinja}
            {%- set res = action_response -%}
            {%- if res.status == 'ok' -%}
              {%- set i = res['items'][0] -%}
              {%- if res.days -%}Okay, {{ botty_aktion }} {{ tage(res.days) }} um {{ uhrzeit(as_local(as_datetime(i.start))) }} geplant.
              {%- else -%}Okay, {{ botty_aktion }} {{ zeitpunkt(i.start) }} geplant.
              {%- endif -%}
            ${r.notUnderstood}
            ${r.failed}
            {%- else -%}Das hat nicht geklappt.
            {%- endif -%}
          '';
        };
      };
    };
}
