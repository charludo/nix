{ config, ... }:
let
  e = config.hass.entities;
  inherit (config.hass.botty) cleanRoom;
in
{
  hass.voice.intents = {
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

    BottyWohnzimmer = {
      sentences = [
        "(Reinige|Sauge|Botty) [im|das|ins] Wohnzimmer"
        "[Botty] Wohnzimmer (reinigen|saugen)"
      ];
      script = {
        action = cleanRoom.wohnzimmer;
        speech.text = "Reinige Wohnzimmer.";
      };
    };

    BottyBuero = {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Reinige [im|das|ins] (Büro|Arbeitszimmer)"
        "Sauge [im|das|ins] (Büro|Arbeitszimmer)"
        "Botty [im|das|ins] (Büro|Arbeitszimmer)"
        "[Botty] (Büro|Arbeitszimmer) (reinigen|saugen)"
      ];
      script = {
        action = cleanRoom.buro;
        speech.text = "Reinige Büro.";
      };
    };

    BottyKueche = {
      sentences = [
        "(Reinige|Sauge|Botty) [in der|in die|die] Küche"
        "[Botty] Küche (reinigen|saugen)"
      ];
      script = {
        action = cleanRoom.kueche;
        speech.text = "Reinige Küche.";
      };
    };

    BottySofa = {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Reinige [vor|unter|am] [dem] (Fernseher|Sofa)"
        "Sauge [vor|unter|am] [dem] (Fernseher|Sofa)"
        "Botty [vor|unter|am] [dem] (Fernseher|Sofa)"
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Botty [vorm|vor dem] (Sofa|Fernseher) (reinigen|saugen)"
        "[vorm|vor dem] (Sofa|Fernseher) (reinigen|saugen)"
      ];
      script = {
        action = cleanRoom.sofa;
        speech.text = "Reinige Sofa.";
      };
    };
  };
}
