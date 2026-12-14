{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.linux-voice-assistant;
  stateDir = "/var/lib/linux-voice-assistant";

  # LVA reads wake words from <origin>/<engine> below its wake word root. The
  # downloaded origin has to be writable, so it points into the state directory.
  wakeWordRoot = pkgs.runCommand "linux-voice-assistant-wake-words" { } ''
    bundled=${cfg.package}/${pkgs.python3.sitePackages}/wakewords/internal
    mkdir -p $out/internal/microwakeword $out/internal/openwakeword $out/custom/microwakeword $out/custom/openwakeword
    ${
      if cfg.internalWakeWords == null then
        ''
          ln -s $bundled/microwakeword/* $out/internal/microwakeword/
          ln -s $bundled/openwakeword/* $out/internal/openwakeword/
        ''
      else
        lib.concatMapStrings (id: ''
          ln -s $bundled/microwakeword/${id}.{tflite,json} $out/internal/microwakeword/
        '') ([ "stop" ] ++ cfg.internalWakeWords)
    }
    ${lib.concatMapStrings (dir: ''
      ln -s ${dir}/* $out/custom/microwakeword/
    '') cfg.wakeWordDirs}
    ln -s ${stateDir}/downloaded $out/downloaded
  '';
in
{
  options.services.linux-voice-assistant = {
    enable = lib.mkEnableOption ''
      Linux-Voice-Assistant, a voice satellite that Home Assistant sees as an
      ESPHome device. Wake word detection (microWakeWord) runs locally; HA
      connects to it on port 6053. Wake word, pipeline and sensitivity are
      chosen on the device page in HA and persisted by LVA itself
    '';

    package = lib.mkPackageOption pkgs.ours "linux-voice-assistant" { };

    name = lib.mkOption {
      type = lib.types.str;
      default = config.networking.hostName;
      defaultText = lib.literalExpression "config.networking.hostName";
      description = "Device name shown in Home Assistant.";
    };

    audioInputDevice = lib.mkOption {
      type = lib.types.str;
      example = "ReSpeaker";
      description = "Microphone, matched as a substring against the PipeWire source names.";
    };

    audioInputChannels = lib.mkOption {
      type = lib.types.enum [
        1
        2
      ];
      default = 1;
      description = "Channels to capture from the microphone.";
    };

    audioOutputDevice = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "alsa/sysdefault:CARD=Dummy";
      description = "mpv audio device for responses and sounds. `null` uses the default sink.";
    };

    audioBuffer = lib.mkOption {
      type = lib.types.numbers.nonnegative;
      default = 0.8;
      description = "Seconds of audio mpv keeps ahead of the output; every sound plays this much later. LVA's 0.8 is meant for PulseAudio/PipeWire.";
    };

    wakeModel = lib.mkOption {
      type = lib.types.str;
      default = "okay_nabu";
      description = ''
        Wake word model used until one is chosen in Home Assistant, which
        then takes precedence. Stick to microWakeWord models on aarch64:
        openWakeWord models crash there (see the package).
      '';
    };

    wakeWordDirs = lib.mkOption {
      type = lib.types.listOf lib.types.path;
      default = [ ];
      example = lib.literalExpression "[ pkgs.ours.wohnzimmer-wake-words ]";
      description = ''
        Extra directories with wake word models (`<id>.tflite` plus its
        `<id>.json` manifest), offered in Home Assistant as custom wake words
        next to the bundled ones.
      '';
    };

    internalWakeWords = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf lib.types.str);
      default = null;
      example = [ ];
      description = ''
        Ids of the bundled microWakeWord models that are offered in Home Assistant.
        `null` offers all bundled wake words, including the openWakeWord ones.
        The `stop` model is always kept.
      '';
    };

    peripheralApi = lib.mkEnableOption ''
      LVA's peripheral WebSocket API on 127.0.0.1:6055, which LED and button
      controllers use to follow and control the assistant
    '';

    sttPreRoll = lib.mkOption {
      type = lib.types.numbers.between 0 5;
      default = 0;
      example = 1.0;
      description = ''
        Seconds of audio from before the wake word detection sent ahead of
        every speech-to-text stream (streams without a wake word get silence
        instead), so a command said straight after the wake word keeps its
        start and the STT hears it in context. The STT server must strip the
        wake word again (wyoming-parakeet-npu `--wake-pre-roll` with the
        same value and `--wake-word` for each of `wakePhrases`). Home
        Assistant's own end-of-speech detection then hears the wake word as
        speech: set "finished speaking detection" on the device page to
        relaxed. 0 turns it off.
      '';
    };

    wakePhrases = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = lib.unique (lib.concatMap (dir: dir.wakePhrases or [ ]) cfg.wakeWordDirs);
      defaultText = lib.literalExpression "the `wakePhrases` passthru of each of `wakeWordDirs`";
      description = "The wake words as spoken, for an STT server that strips them (see `sttPreRoll`).";
    };

    extraArgs = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra command line arguments.";
    };

    activationLog = {
      enable = lib.mkEnableOption ''
        a log of every wake word activation in /var/lib/lva-activation-log:
        one JSON line per activation (wake word, transcript, reply, errors,
        event timings) plus its audio, from a few seconds before the wake word
        until the pipeline is idle again. Needs `peripheralApi`
      '';

      audioTarget = lib.mkOption {
        type = lib.types.str;
        example = "alsa_input.usb-SEEED_ReSpeaker_4_Mic_Array__UAC1.0_-00.mono-fallback";
        description = "PipeWire node name of the microphone (`pw-cli ls Node`).";
      };

      retentionDays = lib.mkOption {
        type = lib.types.ints.positive;
        default = 30;
        description = "Days of audio and day folders kept; the JSON logs are kept.";
      };

      scoreFloor = lib.mkOption {
        type = lib.types.nullOr lib.types.float;
        default = 0.05;
        description = ''
          Log every peak of a wake word's score at or above this to
          scores.jsonl, whether LVA woke up or not, to find near misses.
          `null` turns score logging off.
        '';
      };

      recordAbove = lib.mkOption {
        type = lib.types.float;
        default = 0.2;
        description = "Score peaks at or above this also get an audio clip.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    # LVA reads the mic through the Pulse API. A satellite has no logged-in
    # users, so PipeWire runs system-wide and LVA is a plain system service.
    security.rtkit.enable = true;
    services.pipewire = {
      enable = true;
      pulse.enable = true;
      alsa.enable = true;
      systemWide = true;
    };

    users.users.lva = {
      isSystemUser = true;
      group = "lva";
      extraGroups = [
        "audio" # ALSA devices opened directly, e.g. a dummy output card
        "pipewire" # the system-wide PipeWire sockets
      ];
    };
    users.groups.lva = { };

    systemd.services.linux-voice-assistant = {
      description = "Linux-Voice-Assistant (ESPHome voice satellite)";
      wantedBy = [ "multi-user.target" ];
      wants = [
        "network-online.target"
        "pipewire-pulse.socket"
        "wireplumber.service"
      ];
      after = [
        "network-online.target"
        "pipewire-pulse.socket"
        "wireplumber.service"
      ];
      environment.PULSE_SERVER = "unix:/run/pulse/native";
      serviceConfig = {
        ExecStart = lib.escapeShellArgs (
          [
            (lib.getExe cfg.package)
            "--name"
            cfg.name
            "--audio-input-device"
            cfg.audioInputDevice
            "--audio-input-channels"
            (toString cfg.audioInputChannels)
            "--wake-model"
            cfg.wakeModel
            "--preferences-file"
            "${stateDir}/preferences.json"
            "--wake-word-root-dir"
            "${wakeWordRoot}"
            "--port"
            "6053"
          ]
          ++ lib.optionals (cfg.audioOutputDevice != null) [
            "--audio-output-device"
            cfg.audioOutputDevice
          ]
          ++ [
            "--audio-buffer"
            (toString cfg.audioBuffer)
          ]
          ++ (
            if cfg.peripheralApi then
              [
                "--peripheral-host"
                "127.0.0.1"
              ]
            else
              [ "--disable-peripheral-api" ]
          )
          ++ lib.optionals (cfg.sttPreRoll > 0) [
            "--stt-pre-roll"
            (toString cfg.sttPreRoll)
          ]
          ++ lib.optionals (cfg.activationLog.enable && cfg.activationLog.scoreFloor != null) [
            "--wake-word-score-floor"
            (toString cfg.activationLog.scoreFloor)
          ]
          ++ cfg.extraArgs
        );
        User = "lva";
        Group = "lva";
        StateDirectory = [
          "linux-voice-assistant"
          "linux-voice-assistant/downloaded/microwakeword"
          "linux-voice-assistant/downloaded/openwakeword"
        ];
        # Also covers starting before the network is up: LVA picks its
        # interface and IP once at startup and exits without one.
        Restart = "always";
        RestartSec = 5;
      };
    };

    networking.firewall.allowedTCPPorts = [ 6053 ]; # ESPHome API, HA connects in
    networking.firewall.allowedUDPPorts = [ 5353 ]; # mDNS, for HA's auto-discovery

    assertions = [
      {
        assertion = cfg.activationLog.enable -> cfg.peripheralApi;
        message = "services.linux-voice-assistant.activationLog needs peripheralApi.";
      }
    ];

    # A second capture client next to LVA; PipeWire shares the microphone.
    systemd.services.lva-activation-log = lib.mkIf cfg.activationLog.enable {
      description = "Log and record every Linux-Voice-Assistant activation";
      wantedBy = [ "multi-user.target" ];
      after = [
        "linux-voice-assistant.service"
        "wireplumber.service"
      ];
      path = [ pkgs.pipewire ]; # pw-record
      environment.PIPEWIRE_RUNTIME_DIR = "/run/pipewire";
      serviceConfig = {
        ExecStart = lib.escapeShellArgs [
          (lib.getExe pkgs.ours.lva-activation-log)
          "--target"
          cfg.activationLog.audioTarget
          "--dir"
          "/var/lib/lva-activation-log"
          "--retention-days"
          (toString cfg.activationLog.retentionDays)
          "--record-above"
          (toString cfg.activationLog.recordAbove)
          "--wake-word-root-dir"
          "${wakeWordRoot}"
        ];
        User = "lva";
        Group = "lva";
        StateDirectory = "lva-activation-log";
        Restart = "always";
        RestartSec = 5;
      };
    };
  };
}
