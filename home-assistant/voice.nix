{ config, ... }:
let
  e = config.hass.entities;
in
{
  # The first command after a break spends 1.2-2 s in the default agent
  # (52 of 63 commands after >30 min idle, Nov 12-20; "Voice pipeline —
  # trace Nov 20.md"). Suspected: slot lists, gazetteer and intent cache
  # dropped on any entity add/remove and rebuilt on the next command. Debug
  # shows "Clearing slot lists", "Full intents load completed in ..." and
  # "Recognize done in ...". Remove once the cause is known; it also dumps
  # the exposed entity names on every rebuild.
  services.home-assistant.config.logger.logs."homeassistant.components.conversation" = "debug";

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

  # The mic only reopens after a question; "und …" continues after the wake
  # word ("Computer, und morgen?"). See voice-pipeline/TALKBACK-SETUP.md.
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
    # First guess; tune from the closest_intent_follow_up events.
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
      satellites = [ "satellite-wohnzimmer" ];
      target = e.media_player.living_room;
    }
  ];
}
