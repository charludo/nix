{ config, ... }:
let
  a = config.hass.areaNames;
in
{
  # After a re-map (all values in map mm):
  # - rooms: image.botty_live_map's `rooms` attribute; keys are the segment IDs,
  #   x0/y0/x1/y1 the bounding box (usable as a whole-room zone). It has no
  #   names: identify a room by running app_segment_clean with its ID.
  # - zones: draw and start a zone clean in the map card while Developer Tools ->
  #   Events listens to `call_service`; service_data.params is
  #   [[x1, y1, x2, y2, repeats]]. Fallback: miio debug log, "app_zoned_clean".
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
