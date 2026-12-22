{
  lib,
  pkgs,
  outputs,
  ...
}:
let
  # The satellites send audio from before their wake word detection ahead
  # of each command (services.linux-voice-assistant.sttPreRoll); the STT
  # strips the wake word again. Taken from their configs so both sides agree:
  # the Pi's LVA and the ESP satellites (`pkgs.ours.satellite-firmware`).
  satellites = map (c: c.config.services.linux-voice-assistant) (
    lib.attrValues (
      lib.filterAttrs (name: _: lib.hasPrefix "satellite-" name) outputs.nixosConfigurations
    )
  );
  espSatellites = lib.attrValues pkgs.ours.satellite-firmware.satellites;
  preRolls = lib.unique (
    map (s: s.sttPreRoll) satellites ++ map (s: s.config.sttPreRoll) espSatellites
  );
  preRoll = if preRolls == [ ] then 0 else lib.head preRolls;
  wakePhrases = lib.unique (
    lib.concatMap (s: s.wakePhrases) satellites
    ++ lib.concatMap (s: lib.mapAttrsToList (_: w: w.phrase) s.config.wakeWords) espSatellites
  );
  # One server for all satellites, so one pre-roll.
  preRollAgrees = lib.length preRolls <= 1;

  # Speech-to-text: Moondream's Parakeet Ultra (a fine-tune of Parakeet TDT
  # 0.6B v3) on the NPU via cibernox/wyoming-parakeet-on-intel-npu, which
  # compiles onnx-asr's encoder (static-shape buckets) and decoder for the
  # NPU. Winner of the STT comparison (see the voice pipeline ToDo).
  stt = {
    repo = "Masterx/parakeet-tdt-0.6b-ultra-onnx";
    # Our fine-tune of it (pkgs/by-name/parakeet-ultra-marie): its fp32 encoder and decoder replace the repo's,
    # which still supplies the int8 files onnx-asr loads before the server swaps in the NPU shims. null: the repo's
    # own model (dataDir "/var/lib/wyoming-parakeet-npu/ultra" still holds it, compiled).
    model = pkgs.ours.parakeet-ultra-marie;
    port = 10300;
    dataDir = "/var/lib/wyoming-parakeet-npu/" + (if stt.model == null then "ultra" else "ultra-marie");
  };

  # Our model's files into the server's model directory before the bootstrap, which then only fetches what is still
  # missing (the int8 files) and builds the static decoder IR. When the model changes, the decoder IR and the
  # compiled NPU blobs go too: the bootstrap only builds the IR if it is missing.
  sttModelFiles = [
    "config.json"
    "vocab.txt"
    "nemo128.onnx"
    "encoder-model.onnx"
    "encoder-model.onnx.data"
    "decoder_joint-model.onnx"
  ];
  installSttModel = pkgs.writeShellScript "install-stt-model" ''
    set -eu
    dir=${stt.dataDir}/nemo-parakeet-tdt-0.6b-v3
    stamp=$dir/.model-source
    if [ "$(cat "$stamp" 2>/dev/null)" != ${stt.model} ]; then
      mkdir -p "$dir"
      rm -rf ${stt.dataDir}/static_decoder ${stt.dataDir}/ov_cache
      for f in ${lib.escapeShellArgs sttModelFiles}; do
        cp --no-preserve=mode,ownership ${stt.model}/"$f" "$dir/$f.tmp"
        mv "$dir/$f.tmp" "$dir/$f"
      done
      echo ${stt.model} > "$stamp"
    fi
  '';

  # Text-to-speech: Kyutai Pocket TTS (German model) via
  # marco-taylor/pocket-tts-german-wyoming. Advertises all 27 German preset
  # voices; the one used is picked per pipeline in HA. Shortlist: alba, anna,
  # charles, eve, jean, mary, michael, paul.
  tts = {
    port = 10200;
    voice = "eve"; # fallback for requests without a voice
    speed = "1.1"; # 0.8–1.2, time-stretched after synthesis; 1.0 bypasses it
    # All voices sound a bit muffled; +6 dB above 3 kHz ("shelf6") was the
    # clearest without changing the voice. Applies to every voice; 0 bypasses.
    treble = {
      db = "6";
      hz = "3000";
    };
    trimSilenceDb = "-35"; # dBFS
    dataDir = "/var/lib/pocket-tts";
  };
in
{
  vm = {
    id = 2402;
    name = "SRV-VOICE";
    # The nightly unsupervised update switches to the system CI built from the
    # repo's default branch, which still has the old voice setup: it reverted
    # the VM and rebooted it on Oct 26 and 27. Off until this config is merged.
    unsupervisedUpdates = false;
    runOnGPUHost = true;
    # Intel NPU passed through for speech-to-text (see modules/vms/npu.nix).
    hardware.npu = {
      enable = true;
      fullSpeed = true;
    };

    # TTS (Pocket) is the only real CPU user (~3 cores while speaking); STT
    # runs on the NPU and needs ~0.2 CPU-s per command. 8 vCPUs on 0-7 were no
    # faster than 6 unpinned, as vCPUs also landed on E-cores.
    hardware.cores = 4;
    # Core Ultra 5 225H on px-gpu: 0-3 P-cores, 4-7 and 8-11 E-core clusters,
    # 12-13 LP-E cores (`cat /sys/devices/cpu_core/cpus`, `lscpu -e`). Pinned to
    # the P-cores. Only applied when the image is created; on the existing VM:
    # `qm set 2402 --cores 4 --affinity 0-3`.
    hardware.affinity = "0-3";
    # 4.5 GB in use; headroom for compiling the encoder buckets at startup.
    hardware.memory = 16384;
    hardware.storage = "64G";

    networking.openPorts.tcp = [
      tts.port
      stt.port
    ];
  };

  systemd.services.pocket-tts = {
    description = "Wyoming Pocket TTS (German) text-to-speech";
    wantedBy = [ "multi-user.target" ];
    after = [ "network-online.target" ];
    wants = [ "network-online.target" ];
    environment = {
      POCKET_TTS_LANGUAGE = "german";
      POCKET_TTS_VOICE = tts.voice;
      POCKET_TTS_SPEED = tts.speed;
      POCKET_TTS_TREBLE_DB = tts.treble.db;
      POCKET_TTS_TREBLE_HZ = tts.treble.hz;
      POCKET_TTS_TRIM_SILENCE_DB = tts.trimSilenceDb;
      POCKET_TTS_THREADS = "4"; # upstream maximum
      # Upstream's default int8 weights suit the N100; on this CPU full
      # precision is far faster (first audio 0.12 s instead of 0.79 s).
      POCKET_TTS_QUANTIZE = "false";
      # Spells out numbers, times, dates, temperatures and units; the model
      # garbles digits otherwise.
      POCKET_TTS_NORMALIZE = "true";
      POCKET_TTS_NORMALIZER = "safe";
      # In every reply, also remembrance's default timer names. Only word starts:
      # "Küchentimer" stays.
      POCKET_TTS_PRONOUNCE = "Timer=Teimer";
      POCKET_TTS_DOWNLOAD_VOICES = "true";
      POCKET_TTS_MODELS_DIR = "${tts.dataDir}/models";
      POCKET_TTS_VOICES_DIR = "${tts.dataDir}/voices";
      WYOMING_HOST = "0.0.0.0";
      WYOMING_PORT = toString tts.port;
      SSL_CERT_FILE = "/etc/ssl/certs/ca-certificates.crt";
    };
    serviceConfig = {
      ExecStart = lib.getExe pkgs.ours.pocket-tts-german-wyoming;
      DynamicUser = true;
      StateDirectory = lib.removePrefix "/var/lib/" tts.dataDir;
      # The first start downloads the model (~220 MB) and the voices.
      TimeoutStartSec = "15min";
      Restart = "on-failure";
      RestartSec = 10;
    };
  };

  assertions = [
    {
      assertion = preRollAgrees;
      message = "All satellites need the same sttPreRoll (services.linux-voice-assistant or pkgs/by-name/satellite-firmware/satellites.nix; one STT server), got ${toString preRolls}.";
    }
  ];

  systemd.services.wyoming-parakeet-npu = {
    description = "Wyoming Parakeet speech-to-text on the Intel NPU";
    wantedBy = [ "multi-user.target" ];
    after = [
      "network-online.target"
      "npu-full-speed.service"
    ];
    wants = [
      "network-online.target"
      "npu-full-speed.service"
    ];
    environment.HF_REPO = stt.repo;
    serviceConfig = {
      # Our model's files (if any), then the bootstrap: downloads missing model files, builds the static decoder IR.
      ExecStartPre = lib.optional (stt.model != null) installSttModel ++ [
        "${lib.getExe' pkgs.ours.wyoming-parakeet-npu "wyoming-parakeet-npu-bootstrap"} --data-dir ${stt.dataDir}"
      ];
      ExecStart = lib.escapeShellArgs (
        [
          (lib.getExe pkgs.ours.wyoming-parakeet-npu)
          "--uri"
          "tcp://0.0.0.0:${toString stt.port}"
          "--data-dir"
          stt.dataDir
          "--language"
          "de"
          "--device"
          "NPU"
          # Commands take 2.5 s (median), 3.4 s (90 %), 5.4 s at most in our 100
          # test recordings. Audio longer than the largest bucket is truncated,
          # which only hits TV or stray speech. All buckets compile at startup and
          # are cached in ov_cache (a 20 s bucket needs ~11 GB of RAM to compile).
          "--encoder-buckets"
          "1.8,3.2,5,10"
          "--encoder-lazy-buckets"
          ""
          # Decide the end of speech here instead of waiting for HA's VAD
          # (Silero + Smart Turn; HA's stays as the fallback). Defaults as
          # benchmarked ("End of speech — plan.md"): Silero 0.5, finished above
          # 0.7, end anyway after 0.6 s.
          "--endpointing"
          # Ask Smart Turn after 0.1 s of silence (default 64 ms) and transcribe
          # the cut with 0.3 s of silence appended: together they stop clipped
          # last words ("stumm" -> "sturm"). Replay of 414 real commands
          # (Nov 14): 77 -> 65 wrong intent/slots out of 386; the 60 ms of extra
          # waiting is offset by the faster Smart Turn and parallel STT.
          "--turn-ask-after"
          "0.1"
          "--pad-end"
          "0.3"
          # After an undecided "not finished" (>= 0.3), ask again every 0.096 s
          # instead of waiting for the 0.6 s fallback. Replay of 414 commands
          # (Nov 29): 14 of 35 fallback endings ~0.3 s earlier, none later, no
          # intent changed. Asking earlier than 0.1 s instead: 24 -> 32 wrong
          # intents out of 345 for 60 ms.
          "--turn-reask-every"
          "0.096"
          "--turn-reask-min"
          "0.3"
          # TODO: FASTER: start transcribing after 64 ms of silence instead of
          # when Smart Turn is asked: the transcript is ready by the verdict
          # (cut -> transcript 124 -> 56 ms median on the NPU), but it misses
          # the end of the audio up to the cut, which clips some last words
          # ("Strahler an." -> "Strahler.", "Büro stumm" -> "Büro Sturm"; about
          # 1 in 150 commands, more in practice). Option "cG", tried live.
          # "--speculate-after"
          # "0.064"
          # TODO: FASTER: 3 Smart Turn threads instead of the default 4; made no
          # measurable difference (±3 ms). Part of option "cG".
          # "--turn-threads"
          # "3"
        ]
        # Wake word pre-roll from the satellites (see `satellites` above).
        ++ lib.optionals (preRoll > 0) (
          [
            "--wake-pre-roll"
            (toString preRoll)
          ]
          ++ lib.concatMap (p: [
            "--wake-word"
            p
          ]) wakePhrases
        )
      );
      DynamicUser = true;
      StateDirectory = lib.removePrefix "/var/lib/" stt.dataDir;
      Environment = [
        "HOME=${stt.dataDir}"
        "XDG_CACHE_HOME=${stt.dataDir}/cache"
      ];
      SupplementaryGroups = [ "render" ]; # /dev/accel/accel0
      # The first start downloads the model and compiles it for the NPU.
      TimeoutStartSec = "30min";
      Restart = "on-failure";
      RestartSec = 10;
    };
  };
}
