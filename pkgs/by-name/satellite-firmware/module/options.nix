{ config, lib, ... }:
let
  inherit (lib) mkOption types;

  ledPhase =
    defaults:
    mkOption {
      type = types.submodule {
        options = {
          effect = mkOption {
            type = types.enum [
              "off"
              "solid"
              "breathe"
              "rainbow"
              "comet_cw"
              "comet_ccw"
              "twinkle"
              "led_beam"
            ];
            default = defaults.effect;
            description = "Ring animation of the phase.";
          };
          color = mkOption {
            type = types.nullOr (
              types.addCheck (types.listOf (types.ints.between 0 255)) (c: lib.length c == 3)
            );
            default = null;
            example = [
              128
              171
              255
            ];
            description = "RGB, 0 to 255 each; null follows the colour of the LED Ring light.";
          };
          speed = mkOption {
            type = types.addCheck types.float (x: x >= 0);
            default = defaults.speed;
            description = "Cycles per second for breathe, comets per second times twelve LEDs for comet, new twinkles per second for twinkle; unused by led_beam and solid.";
          };
          brightness = mkOption {
            type = types.addCheck types.float (x: x >= 0 && x <= 1);
            default = defaults.brightness;
            description = "Phase brightness, multiplied with the brightness of the LED Ring light.";
          };
        };
      };
      default = { };
    };
in
{
  options = {
    name = mkOption {
      type = types.str;
      description = "ESPHome node name, mDNS host and HA device name.";
    };
    board = mkOption {
      type = types.enum [ "xvf3800" ];
      description = "Board profile.";
    };
    wifi.hiddenSsid = mkOption {
      type = types.bool;
      default = false;
      description = "Connect fast to a hidden SSID.";
    };
    wifi.address = mkOption {
      type = types.nullOr types.str;
      default = null;
      example = "192.168.24.50";
      description = "The device's fixed IP or hostname used by ota and logs, e.g. from a DHCP reservation; null keeps ESPHome's default <name>.local.";
    };
    wakeWords = mkOption {
      type = types.addCheck (types.attrsOf (
        types.submodule {
          options = {
            phrase = mkOption {
              type = types.str;
              description = "The spoken wake phrase, e.g. \"Computer\".";
            };
            name = mkOption {
              type = types.str;
              description = "The manifest's `wake_word` display name, as HA and the wake word event see it.";
            };
            manifest = mkOption {
              type = types.path;
              description = "microWakeWord v2 manifest; the tflite sits next to it.";
            };
            probabilityCutoff = mkOption {
              type = types.nullOr types.float;
              default = null;
              description = "Overrides the manifest cutoff.";
            };
          };
        }
      )) (words: words != { });
      description = "Wake words keyed by the model id HA sees; at least one.";
    };
    maxActiveWakeWords = mkOption {
      type = types.ints.positive;
      default = lib.length (lib.attrNames config.wakeWords);
      description = "Wake words HA may activate at once; defaults to the number of wakeWords.";
    };
    sttPreRoll = mkOption {
      type = types.addCheck types.float (x: x >= 0 && x <= 5);
      default = 1.0;
      description = "Seconds of audio sent before the wake word; 0 = off.";
    };
    dspRoute = mkOption {
      type = types.enum [
        "asr"
        "comms"
      ];
      default = "asr";
      description = "Initial value of the DSP route select.";
    };
    wakeSound = mkOption {
      type = types.bool;
      default = false;
      description = "Initial value of the Wake sound switch.";
    };
    restartOnWakeWord = mkOption {
      type = types.bool;
      default = true;
      description = "A wake word during a run restarts it with the new phrase.";
    };
    speaker = mkOption {
      type = types.enum [
        "silent"
        "local"
      ];
      default = "silent";
      description = "silent = no speaker attached; the media player stays wired so the reply copy keeps the timing. local is not implemented.";
    };
    announcementFormat = mkOption {
      type = types.enum [
        "WAV"
        "MP3"
        "FLAC"
      ];
      default = "WAV";
      description = "announcement_pipeline format of the media player.";
    };
    logLevel = mkOption {
      type = types.enum [
        "NONE"
        "ERROR"
        "WARN"
        "INFO"
        "DEBUG"
        "VERBOSE"
        "VERY_VERBOSE"
      ];
      default = "INFO";
      description = "ESPHome logger level.";
    };
    leds = {
      waiting = ledPhase {
        effect = "led_beam";
        speed = 0.0;
        brightness = 0.8;
      };
      listening = ledPhase {
        effect = "led_beam";
        speed = 0.0;
        brightness = 1.0;
      };
      thinking = ledPhase {
        effect = "breathe";
        speed = 1.0;
        brightness = 0.6;
      };
      replying = ledPhase {
        effect = "comet_ccw";
        speed = 1.0;
        brightness = 0.8;
      };
    };
    extraConfig = mkOption {
      type = types.attrs;
      default = { };
      description = "Merged last into the rendered config.";
    };
    assertions = mkOption {
      type = types.listOf types.unspecified;
      default = [ ];
      internal = true;
    };
    esphomeConfig = mkOption {
      type = types.attrs;
      internal = true;
      description = "The ESPHome configuration as nix attrs, for yaml.render, without esphome.project.version.";
    };
  };
}
