{ config, ... }:
let
  a = config.hass.areaNames;
in
{
  hass.devices = {
    media_players = {
      alle = { };
      living_room.area = a.wohnzimmer;
      office.area = a.buro;
      lg_c4.area = a.wohnzimmer;
      # The same Sonos as Music Assistant players (music_assistant.play_media).
      living_room_2.area = a.wohnzimmer;
      office_2.area = a.buro;
    };

    fans.xiaomi_smart_fan.area = a.wohnzimmer;
    suns.sun = { };
    weathers = {
      openweathermap = { };
      zuhause_forecast = { };
    };

    sensors = {
      sun_next_dawn = { };
      sun_next_dusk = { };
    };
  };
}
