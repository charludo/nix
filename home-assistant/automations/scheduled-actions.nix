{ config, ... }:
{
  hass.scheduledActions = {
    wohnzimmer = {
      name = "Wohnzimmer reinigen";
      said = [
        "das Wohnzimmer"
        "Wohnzimmer"
      ];
      steps = config.hass.botty.cleanRoom.wohnzimmer;
    };
    buero = {
      name = "Büro reinigen";
      said = [
        "das Büro"
        "das Arbeitszimmer"
        "Büro"
      ];
      steps = config.hass.botty.cleanRoom.buro;
    };
    kueche = {
      name = "Küche reinigen";
      said = [
        "die Küche"
        "Küche"
      ];
      steps = config.hass.botty.cleanRoom.kueche;
    };
    sofa = {
      name = "Sofa reinigen";
      said = [
        "vor dem Sofa"
        "vor dem Fernseher"
        "das Sofa"
      ];
      steps = config.hass.botty.cleanRoom.sofa;
    };
  };
}
