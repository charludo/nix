{ config, ... }:
let
  a = config.hass.areaNames;
in
{
  hass.devices = {
    input_booleans = {
      settings_garten_anzucht = {
        name = "Garten: Anzucht";
        icon = "mdi:sprout";
        area = a.terrasse;
      };
      settings_garten_bewasserung = {
        name = "Garten: Bewässerung";
        icon = "mdi:water";
        area = a.gewachshaus;
      };
      settings_garten_heizung = {
        name = "Garten: Heizung";
        icon = "mdi:radiator";
        area = a.gewachshaus;
      };

      pumpe_uebersprungen = {
        name = "Pumpe übersprungen (Regen)";
        icon = "mdi:weather-rainy";
        area = a.gewachshaus;
      };

      turalarm = {
        name = "Türalarm";
        area = a.wohnzimmer;
      };
      turalarm_persistent = {
        name = "Türalarm (dauerhaft)";
        area = a.wohnzimmer;
      };
    };

    input_numbers = {
      stunden_sonnenlicht_setzlinge = {
        name = "Sonnenlicht-Stunden (Setzlinge)";
        min = 1;
        max = 24;
        step = 1;
        initial = 14;
        area = a.terrasse;
      };
    };
  };
}
