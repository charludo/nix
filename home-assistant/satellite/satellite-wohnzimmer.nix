{
  config,
  lib,
  pkgs,
  secrets,
  ...
}:
{
  networking = {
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
          # On the AP's 5 GHz radio the brcmfmac link goes deaf while associated.
          band = "bg";
          # 2 = disable: brcmfmac power saving deafens the link.
          powersave = 2;
        };
        wifi-security = {
          key-mgmt = "wpa-psk";
          psk = "$ANATIDAE_QUAKI_PSK";
          # 1 = disable: NetworkManager 1.58 offers SAE on wpa-psk, which
          # brcmfmac can't authenticate; SAE requires PMF, so this keeps WPA2-PSK.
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

  # Flashed with the 1-channel firmware (ASR audio only); a replacement unit
  # ships with the 6-channel one and needs:
  #   sudo respeaker-dfu --download \
  #     $(nix build --print-out-paths .#respeaker-dfu)/share/respeaker/1_channel_firmware.bin
  hardware.respeaker-mic-array = {
    enable = true;
    leds = true;
    # GAMMA_NN_SR is locked at 1.1 in the 1-channel firmware and ignores writes.
    # HPFONOFF 2 (125 Hz): the wake word models were trained at this setting.
    tuning = {
      MIN_NN_SR = 0.15;
      HPFONOFF = 2;
      CNIONOFF = 0;
    };
  };

  # Wake word, pipeline and sensitivity are set on the device page in HA.
  services.linux-voice-assistant = {
    enable = true;
    name = config.networking.hostName;
    audioInputDevice = "ReSpeaker";
    audioOutputDevice = "alsa/sysdefault:CARD=Dummy";
    # Never heard (tts_relay plays the replies); a buffer only delays it.
    audioBuffer = 0;
    wakeModel = "computer_wohnzimmer";
    wakeWordDirs = [ pkgs.ours.wohnzimmer-wake-words ];
    internalWakeWords = [ ];
    peripheralApi = true; # for the LED ring and the activation log
    # Sends the wake word along (SRV-VOICE strips it): commands said straight
    # after it lose their first syllables otherwise. 1 s holds the whole word;
    # less leaves a junk tail. Needs "Sprechpausen-Erkennung" = relaxed in HA.
    sttPreRoll = 1.0;
    # 32 ms chunks (default 64 ms): end-of-speech is detected sooner.
    extraArgs = [
      "--audio-input-block-size"
      "512"
      # Waiting for the wake sound (silent anyway) cuts off the start of commands.
      "--listen-during-wake-sound"
      # Default 0.5 s; "finished" means heard, so less margin is needed.
      "--continue-conversation-delay"
      "0.25"
    ];
    activationLog = {
      enable = true;
      audioTarget = "alsa_input.usb-SEEED_ReSpeaker_4_Mic_Array__UAC1.0_-00.mono-fallback";
    };
  };

  # Wake word training material, ~1.2 GB a day: move the files off now and
  # then. Named -nix so its conflict stops a transient unit of the same name.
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

  # Silent sink for LVA: audio played into the ReSpeaker loops back into its
  # capture. Replies go to the Sonos via tts_relay.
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
