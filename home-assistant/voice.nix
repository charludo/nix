{ config, ... }:
let
  e = config.hass.entities;
in
{
  hass.voice.defaultLanguage = "de";
  hass.voice.ttsVolume = 0.35;
  hass.voice.extraConfig.de.skip_words = [ ];
  hass.voice.disableBuiltinIntents = [
    "HassGetWeather"
    "HassClimateGetTemperature"
    "HassVacuumStart"
    "HassTurnOn"
    "HassTurnOff"
    "HassGetState"
    "HassStartTimer"
    "HassCancelTimer"
    "HassCancelAllTimers"
    "HassIncreaseTimer"
    "HassDecreaseTimer"
    "HassPauseTimer"
    "HassUnpauseTimer"
    "HassTimerStatus"
  ];

  hass.closestIntent.followUps = {
    words.de = {
      yes = [
        "ja"
        "ja bitte"
        "genau"
        "richtig"
        "gerne"
      ];
      no = [
        "nein"
        "nee"
        "falsch"
      ];
      cancel = [
        "abbrechen"
        "vergiss es"
        "egal"
        "stopp"
        "aus"
        "danke"
        "nein danke"
      ];
    };
    confirm_below = 80;
    confirm.phrase.de = "Meintest du: {sentence}?";
    continuation.lead_words.de = [ "und" ];
    answers.reask = false;
  };

  hass.voice.sounds = {
    acknowledge = ./assets/sounds/acknowledge-synth.mp3;
    timer = ./assets/sounds/timer-chimes.mp3;
    reminder = ./assets/sounds/reminder-friendly.mp3;
    alarmclock = ./assets/sounds/wecker-chipper.mp3;
    error = ./assets/sounds/error-soft.mp3;
  };

  hass.ttsRelay = [
    {
      name = "Wohnzimmer";
      satellites = [
        "satellite-wohnzimmer"
        "satellite-kueche"
        "satellite-fernseher"
      ];
      target = e.media_player.living_room;
      liveDuck = true;
    }
    {
      name = "Büro";
      satellites = [ "satellite-buero" ];
      target = e.media_player.office;
      liveDuck = true;
    }
  ];

  hass.activationLog.enable = true;
}
