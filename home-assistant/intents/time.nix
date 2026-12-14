{ lib, ... }:
{
  hass.voice.intents = {
    ZeitUhrzeit = {
      sentences = [
        "Wie (spät|viel Uhr) ist es"
        "Uhrzeit"
        # Parakeet's version of "Uhrzeit".
        "Woodland"
        # Parakeet's versions of "Uhrzeit" / "Wie spät": "Website" went to
        # MusikNaechster ("Weiter") and started the music, the others to
        # TimerStellen / WeckerStellen.
        "Website"
        "Wie (später|schlägt)"
      ];
      script.speech.text = "Es ist {{ now().strftime('%H:%M') }}.";
    };

    ZeitDatum = {
      sentences = [
        "(Welches|Was für ein) Datum (haben wir|ist heute)"
        "Was ist [heute] das Datum"
        "Datum"
      ];
      script.speech.text = ''
        ${lib.ha.voice.jinja}
        Heute ist {{ wochentag(now()) }}, der {{ now().day }}. {{ monat(now()) }} {{ now().year }}.
      '';
    };

    ZeitWochentag = {
      sentences = [
        "Welcher (Tag|Wochentag) ist heute"
        "Welchen (Tag|Wochentag) haben wir"
        "Was ist heute für ein (Wochentag|Tag)"
        "Wochentag"
      ];
      script.speech.text = ''
        ${lib.ha.voice.jinja}
        Heute ist {{ wochentag(now()) }}.
      '';
    };
  };
}
