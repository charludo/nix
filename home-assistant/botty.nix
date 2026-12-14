{ config, ... }:
let
  a = config.hass.areaNames;
in
{
  # Re-doing the setup after a re-map (all values are in vacuum map space, mm):
  # - rooms: Developer Tools -> States -> image.botty_live_map, attribute
  #   `rooms`. Keys are the segment IDs for `rooms` below; x0/y0/x1/y1 are the
  #   room's bounding box and can be used as a whole-room zone. Names are not
  #   given, so identify a room by running app_segment_clean with that ID.
  # - zones: draw the rectangle in the map card/app and start the clean, with
  #   Developer Tools -> Events listening to `call_service`. The event's
  #   service_data.params is [[x1, y1, x2, y2, repeats]]. (Raw packet alternative:
  #   logger.set_level {miio: debug} and look for "app_zoned_clean" in the log.)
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
