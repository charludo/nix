{ respeaker, ... }:
{
  name = "example";
  board = "xvf3800";
  wifi.address = "192.168.24.50";
  leds.thinking = {
    effect = "twinkle";
    color = [
      128
      171
      255
    ];
    speed = 1.5;
    brightness = 1.0;
  };
  wakeWords = {
    kenobi = {
      phrase = "Kenobi";
      name = "Kenobi";
      manifest = "${respeaker}/microwakeword/models/v2/kenobi.json";
    };
    snooze = {
      phrase = "Snooze";
      name = "Snooze";
      manifest = "${respeaker}/microwakeword/models/v2/snooze.json";
    };
  };
}
