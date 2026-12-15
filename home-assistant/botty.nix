{ config, ... }:
let
  a = config.hass.areaNames;
in
{
  # Map space, mm. After a re-map: segment IDs are in image.botty_live_map's
  # `rooms` attribute (unnamed); zones are service_data.params of the
  # `call_service` event when a drawn zone is cleaned: [[x1, y1, x2, y2, repeats]].
  hass.botty = {
    zones = {
      sofa = {
        name = "Sofa";
        said = [
          "vor dem Sofa"
          "vor dem Fernseher"
          "das Sofa"
        ];
        x1 = 24601;
        y1 = 23474;
        x2 = 27927;
        y2 = 26098;
      };
      kueche = {
        name = "Küche";
        said = [
          "die Küche"
          "Küche"
        ];
        x1 = 29859;
        y1 = 21837;
        x2 = 31409;
        y2 = 25715;
      };
      wohnzimmer = {
        name = "Wohnzimmer";
        said = [
          "das Wohnzimmer"
          "Wohnzimmer"
        ];
        x1 = 24800;
        y1 = 18350;
        x2 = 32950;
        y2 = 26000;
      };
      buro = {
        name = "Büro";
        said = [
          "das Büro"
          "das Arbeitszimmer"
          "Büro"
        ];
        x1 = 24750;
        y1 = 16100;
        x2 = 28050;
        y2 = 19950;
      };
    };
    rooms = [
      2 # Wohnzimmer
      1 # Büro
    ];
  };

  hass.devices = {
    vacuums.botty.area = a.wohnzimmer;
    images.botty_live_map.area = a.wohnzimmer;
    sensors = {
      botty_current_clean_area.area = a.wohnzimmer;
      botty_aktuelle_reinigungsdauer.area = a.wohnzimmer;
      botty_aktueller_reinigungsbereich.area = a.wohnzimmer;
      botty_restkapazitat_der_hauptburste.area = a.wohnzimmer;
      botty_restkapazitat_der_seitenburste.area = a.wohnzimmer;
      botty_filter_restkapazitat.area = a.wohnzimmer;
      botty_bis_sensorreinigung_verbleibend.area = a.wohnzimmer;
    };
  };
}
