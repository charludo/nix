{
  lib,
  fetchFromGitHub,
  fetchurl,
  addDriverRunpath,
  python3Packages,
}:
let
  # Pipecat's end-of-turn model (BSD-2-Clause), for `--endpointing`.
  smartTurnModel = fetchurl {
    name = "smart-turn-v3.2-cpu.onnx";
    url = "https://huggingface.co/pipecat-ai/smart-turn-v3/resolve/f766f81d3cfdf7737ac64aad813d91bbfd56bf93/smart-turn-v3.2-cpu.onnx";
    hash = "sha256-K7AmMWsUpmBIanWxczzT+6uML9AxTcmve+SfjMqWfk8=";
  };
in
python3Packages.buildPythonApplication {
  pname = "wyoming-parakeet-npu";
  version = "0.1.0-unstable-2026-05-25";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "cibernox";
    repo = "wyoming-parakeet-on-intel-npu";
    rev = "238b52b0c47346295599417abe53ea02e2343f59";
    hash = "sha256-C6yXVBoZhgY6Yj6y83Lsy0MlCHDtJ8EXddfRLFNNwhk=";
  };

  # Model repo selectable via HF_REPO (e.g. Parakeet Ultra), with v3 as the
  # fallback for files an export lacks.
  patches = [
    ./bootstrap-hf-repo.patch
    # `--endpointing`: decide the end of speech here (Silero VAD, then Smart
    # Turn after a short silence) and send the transcript before the client
    # stops the audio. Home Assistant takes it and stops streaming, so the
    # faster of its own VAD and this one wins. Benchmarked on 157 recorded
    # commands: 0.38 s instead of 0.78 s from the last word (median), see
    # "End of speech — plan.md".
    ./endpointing.patch
    # `--wake-pre-roll`/`--wake-word`: the satellite sends audio from before
    # its wake word detection ahead of each command (LVA's
    # stt-pre-roll.patch). Strip the wake word from the transcript (as
    # written, else by its position just before the detection point, so a
    # misheard "Alexe" or "Letzter" goes too), and start endpointing after it.
    # Only for streams that start with the satellite's marker: the phone app
    # sends no pre-roll, and there "Spiele" was taken for the wake word.
    # Also retries an empty transcript once with
    # 0.2 s of silence in front (Parakeet sometimes returns nothing,
    # depending on the exact audio length). Replay of the commands since
    # Nov 15: see "Voice pipeline — trace Nov 20.md".
    ./wake-word-pre-roll.patch
    # `--turn-reask-every`/`--turn-reask-min`: after an undecided "not
    # finished", ask Smart Turn again later in the same pause instead of
    # waiting for --end-after-silence. Replay of 414 commands (Nov 29,
    # voice-pipeline/wakeword/eptune/eptune4.py): fallback endings 35 -> 21,
    # no intent changed.
    ./smart-turn-reask.patch
    # Log every Smart Turn answer and speech resuming after one, to see which
    # pauses end a command and which don't.
    ./endpointing-trace.patch
  ];

  postPatch = ''
    substituteInPlace src/wyoming_parakeet_npu/__main__.py \
      --replace-fail '@smartTurnModel@' '${smartTurnModel}'
  '';

  build-system = with python3Packages; [
    setuptools
    wheel
  ];

  dependencies = with python3Packages; [
    huggingface-hub
    numpy
    onnx-asr
    onnxruntime
    openvino
    pysilero-vad
    soundfile
    wyoming
  ];

  # Upstream pins exact versions for its Docker image.
  pythonRelaxDeps = [
    "onnxruntime"
    "wyoming"
  ];
  # nixpkgs installs openvino without dist-info metadata.
  pythonRemoveDeps = [ "openvino" ];

  # The bootstrap (download missing model files, build the static decoder
  # IR) is a separate script upstream, run by its Docker entrypoint.
  # Upstream calls it with an explicit `python`, so it has no shebang; add one
  # so wrapPythonPrograms gives it the package's environment.
  postInstall = ''
    { echo '#!/usr/bin/env python3'; cat scripts/bootstrap.py; } > $out/bin/wyoming-parakeet-npu-bootstrap
    chmod +x $out/bin/wyoming-parakeet-npu-bootstrap

    # The declared entry point calls the async main() without running it;
    # upstream's image starts `python -m wyoming_parakeet_npu` instead.
    cat > $out/bin/wyoming-parakeet-npu <<'EOF'
    #!/usr/bin/env python3
    import asyncio

    from wyoming_parakeet_npu.__main__ import main

    asyncio.run(main())
    EOF
    sed -i 's/^    //' $out/bin/wyoming-parakeet-npu
  '';

  makeWrapperArgs = [
    # OpenVINO's NPU plugin dlopens the Level Zero loader, which finds the
    # NPU driver and compiler (hardware.graphics on NixOS).
    "--prefix"
    "LD_LIBRARY_PATH"
    ":"
    "${addDriverRunpath.driverLink}/lib"
  ];

  pythonImportsCheck = [
    "wyoming_parakeet_npu"
    "wyoming_parakeet_npu.endpointing"
    "wyoming_parakeet_npu.wake_strip"
    "openvino"
    "onnx_asr"
  ];

  meta = {
    description = "Wyoming speech-to-text server running Parakeet TDT on the Intel NPU via OpenVINO";
    homepage = "https://github.com/cibernox/wyoming-parakeet-on-intel-npu";
    license = lib.licenses.mit;
    mainProgram = "wyoming-parakeet-npu";
  };
}
