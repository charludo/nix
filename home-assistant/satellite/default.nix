{
  config,
  lib,
  pkgs,
  secrets,
  ...
}:
{
  networking = {
    # First boot has no agenix key: build the SD image with a plain `networking.wireless` network.
    networkmanager.enable = true;
    networkmanager.ensureProfiles = {
      environmentFiles = [ config.age.secrets.anatidae-quaki-psk.path ];
      profiles.anatidae-quaki = {
        connection = {
          id = "Anatidae Quaki";
          type = "wifi";
        };
        wifi = {
          ssid = "Anatidae Quaki";
          mode = "infrastructure";
          # The AP band-steers clients onto its 5 GHz radio (ch 36), where
          # the Pi's brcmfmac link went deaf after a few minutes while
          # staying associated. A satellite needs a sliver of 2.4 GHz.
          band = "bg";
          # 2 = disable. brcmfmac power saving is the classic cause of a
          # Pi's Wi-Fi going deaf while still associated.
          powersave = 2;
        };
        wifi-security = {
          key-mgmt = "wpa-psk";
          psk = "$ANATIDAE_QUAKI_PSK";
          # 1 = disable. The AP runs WPA2/WPA3 transition mode; since
          # NetworkManager 1.58 a wpa-psk profile also offers SAE, which
          # wpa_supplicant then prefers, and brcmfmac times out every SAE
          # authentication. SAE requires PMF, so this keeps it on WPA2-PSK.
          pmf = 1;
        };
        ipv4.method = "auto";
        ipv6.method = "auto";
      };
    };
    timeServers = [ "192.168.24.1" ];
  };

  snow = {
    useRemoteSudo = true;
    askSudoPassword = false;
    tags = [ "stateless" ];
    buildHost = "gsv";
    targetHost = config.networking.hostName;
  };

  console.enable = false;
  hardware.enableRedistributableFirmware = true;
  environment.systemPackages = with pkgs; [
    libraspberrypi
    raspberrypi-eeprom
  ];

  sdImage.compressImage = false;
  boot.supportedFilesystems.zfs = lib.mkForce false;

  # The array is flashed with the 1-channel firmware (processed ASR audio
  # only). A replacement unit ships with the 6-channel firmware and needs
  # the same treatment:
  #   sudo respeaker-dfu --download \
  #     $(nix build --print-out-paths .#respeaker-dfu)/share/respeaker/1_channel_firmware.bin
  hardware.respeaker-mic-array = {
    enable = true;
    leds = true;
    # Chip defaults except for these. Music or TV masked the voice mostly, so:
    # deeper suppression of non-stationary noise on the ASR output (GAMMA_NN_SR
    # is locked at 1.1 in the 1-channel firmware and ignores writes) and no
    # comfort noise.
    #
    # HPFONOFF 2 (125 Hz): the wake word models were trained on recordings made
    # at this setting. 3 (180 Hz) would suit music bass and male news voices
    # better, but needs a retrain.
    tuning = {
      MIN_NN_SR = 0.15;
      HPFONOFF = 2;
      CNIONOFF = 0;
    };
  };

  # Wake word, pipeline, sensitivity, finished-speaking detection and the
  # area are managed on the device page in Home Assistant.
  services.linux-voice-assistant = {
    enable = true;
    name = config.networking.hostName;
    audioInputDevice = "ReSpeaker";
    audioOutputDevice = "alsa/sysdefault:CARD=Dummy";
    # Never heard (tts_relay plays the replies); a buffer only delays it.
    audioBuffer = 0;
    wakeModel = "computer_wohnzimmer";
    # Own models trained on this room, instead of the bundled ones.
    wakeWordDirs = [ pkgs.ours.wohnzimmer-wake-words ];
    internalWakeWords = [ ];
    peripheralApi = true; # for the LED ring and the activation log
    # Send the wake word along: commands said straight after it start before
    # the detection fires and lose their first syllables, and short commands
    # without it lose the German context ("aus" -> "Out."). SRV-VOICE strips
    # it again. 1 s holds the whole word; 0.3/0.5 s leave its tail as a junk
    # word in front. Needs "Sprechpausen-Erkennung" = relaxed in HA.
    sttPreRoll = 1.0;
    # Send audio in 32 ms chunks (default 64 ms): SRV-VOICE's end-of-speech
    # detection sees the pause sooner.
    extraArgs = [
      "--audio-input-block-size"
      "512"
      # Stream right at the detection instead of after the wake sound: it goes
      # to the silent dummy card anyway, and waiting for it cuts off the start
      # of commands said straight after the wake word.
      "--listen-during-wake-sound"
      # Mic after a question (default 0.5 s): "finished" means heard, so less
      # margin is needed.
      "--continue-conversation-delay"
      "0.25"
    ];
    # Every activation with its audio, to judge false and missed wakes.
    activationLog = {
      enable = true;
      audioTarget = "alsa_input.usb-SEEED_ReSpeaker_4_Mic_Array__UAC1.0_-00.mono-fallback";
    };
  };

  # Continuous living room recording (10-minute FLAC files) as training and
  # test material for our own wake word models. Runs until it's removed or
  # the SD card runs low: ~1.2 GB a day, stops with under 2 GB free. Move the
  # files to hub now and then, then delete them here. Named -nix so it can
  # take over from a transient unit of the same name: the conflict stops that
  # one.
  systemd.services.room-recording-nix = {
    description = "Living room recording for wake word training";
    wantedBy = [ "multi-user.target" ];
    after = [ "pipewire.service" ];
    conflicts = [ "room-recording.service" ];
    path = [
      config.services.pipewire.package
      pkgs.coreutils
    ];
    environment.PIPEWIRE_RUNTIME_DIR = "/run/pipewire";
    script = ''
      while true; do
        if [ "$(df --output=avail -B1M /var/lib/room-recording | tail -1)" -lt 2048 ]; then
          echo "under 2 GB free, stopping"; exit 0
        fi
        f=/var/lib/room-recording/$(date +%Y-%m-%dT%H%M%S.%3N%z).flac
        timeout -s TERM 600 pw-record --target ${config.services.linux-voice-assistant.activationLog.audioTarget} \
          --rate 16000 --channels 1 --format s16 "$f" || [ $? -eq 124 ] || exit 1
      done
    '';
    serviceConfig = {
      User = "lva";
      Group = "lva";
      StateDirectory = "room-recording";
      StateDirectoryMode = "0750";
      Restart = "on-failure";
      RestartSec = "5s";
    };
  };

  # Silent virtual sound card used as LVA's playback sink. Creates ALSA
  # CARD=Dummy. Response audio goes to the Sonos (via tts_relay), not this
  # device: played into the ReSpeaker, the XMOS chip loops it straight back
  # into the capture. The dummy card still paces playback in real time.
  boot.kernelModules = [ "snd-dummy" ];
  # LVA opens the dummy card directly through ALSA; keep WirePlumber off it.
  services.pipewire.wireplumber.extraConfig."51-dummy-ignore"."monitor.alsa.rules" = [
    {
      matches = [ { "device.name" = "~alsa_card.platform-snd_dummy.*"; } ];
      actions.update-props."device.disabled" = true;
    }
  ];

  nvim.enable = true;

  age.secrets.anatidae-quaki-psk.rekeyFile = secrets.anatidae-quaki-psk;
}
