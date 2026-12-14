{
  config,
  secrets,
  ...
}:
{
  imports = [
    ./automations
    ./dashboards
    ./devices
    ./intents
    ./scripts

    ./aranet.nix
    ./areas.nix
    ./assets.nix
    ./botty.nix
    ./buttons.nix
    ./database.nix
    ./lgtv.nix
    ./misc.nix
    ./music-assistant.nix
    ./news.nix
    ./oidc.nix
    ./remembrance
    ./shopping.nix
    ./sonos.nix
    ./voice.nix
    ./wall-clock.nix
    ./waste.nix
    ./weather.nix
    ./xiaomi.nix
  ];

  services.home-assistant = {
    enable = true;
    lovelaceConfigWritable = false;

    extraPackages =
      python3Packages: with python3Packages; [
        ical
      ];

    extraComponents = [
      "default_config"
      "mobile_app"
      "isal"

      "history"

      "google_translate"
    ];

    config = {
      homeassistant = {
        name = "Home";
        unit_system = "metric";
        currency = "EUR";
        country = "DE";
        language = "de";
        time_zone = "Europe/Berlin";
        latitude = "!secret latitude";
        longitude = "!secret longitude";
      };

      logger = {
        default = "warn";
        logs = {
          "custom_components.closest_intent" = "debug";
          "custom_components.echo_wall_clock" = "debug";
          "custom_components.remembrance" = "debug";
          "custom_components.tts_relay" = "debug";
        };
      };
      mobile_app = { };
      history = { };
    };
  };

  age.secrets.hass-secrets = {
    rekeyFile = secrets.hass-secrets;
    path = "${config.services.home-assistant.configDir}/secrets.yaml";
    owner = "hass";
    group = "hass";
  };

  hass.reconciler.enable = true;
  hass.bambu.enable = true;
  hass.mallard.enable = true;
  hass.closestIntent.enable = true;
  # Times, durations and numbers in what was said: `duckling.parse` for the
  # timer, reminder and alarm intents, `duckling.time` for the weather and
  # sun intents.
  hass.duckling.enable = true;
  # PT-P300BT label printer, over the Bluetooth dongle passed through to the
  # VM (shared with the wall clock).
  hass.labelprinter.enable = true;
}
