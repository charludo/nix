{ config, lib, ... }:
let
  silent = lib.ha.voice.silentAction;
  actions = config.hass.news.actions;
in
{
  hass.voice.intents = {
    NewsTagesschau = silent {
      sentences = [
        "[Spiele|Spiel|Starte] [die] Tagesschau"
        "[Spiele|Spiel|Starte] [die] Tagesschau in (hundert|100) Sekunden"
      ];
      script = {
        action = actions.tagesschau;
        speech.text = "Von der Tagesschau.";
      };
    };

    NewsWDRAktuell = silent {
      sentences = [
        "[Spiele|Spiel|Starte] WDR (Aktuell|aktuell)"
      ];
      script = {
        action = actions.wdrAktuell;
        speech.text = "Von WDR Aktuell.";
      };
    };

    NewsTaeglicheZusammenfassung = silent {
      sentences = [
        "[Spiele|Spiel|Starte] [die|meine] Nachrichten"
        "[Spiele|Spiel|Starte] [die|meine] tägliche Zusammenfassung"
      ];
      script = {
        action = actions.summary;
        speech.text = "Hier ist deine tägliche Zusammenfassung.";
      };
    };
  };
}
