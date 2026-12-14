{ config, ... }:
let
  e = config.hass.entities;
in
{
  services.home-assistant.extraComponents = [
    "sonos"
  ];

  services.home-assistant.config = {
    sonos.media_player.hosts = [
      "192.168.24.202" # Wohnzimmer
      "192.168.24.203" # Büro
    ];
  };

  hass.speakers = [
    {
      name = "Wohnzimmer";
      sonos = e.media_player.living_room;
      player = e.media_player.living_room_2;
    }
    {
      name = "Büro";
      sonos = e.media_player.office;
      player = e.media_player.office_2;
    }
  ];
}
