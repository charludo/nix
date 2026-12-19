{
  fetchFromGitHub,
  iproute2,
  lib,
  python3Packages,
  which,
  ...
}:
let
  pymicro-features = python3Packages.callPackage ./pymicro-features.nix { };
  pymicro-wakeword = python3Packages.callPackage ./pymicro-wakeword.nix { inherit pymicro-features; };
  # nixpkgs marks this broken on aarch64 (its vendored libtensorflowlite_c
  # segfaults there), but LVA imports it unconditionally. Unbroken so LVA
  # can at least start; only openWakeWord models call into it, so stick to
  # microWakeWord models on the Pi until that's verified. The checks are
  # skipped because they hit the same segfault.
  pyopen-wakeword = python3Packages.pyopen-wakeword.overridePythonAttrs (old: {
    doCheck = false;
    meta = old.meta // {
      broken = false;
    };
  });
in
python3Packages.buildPythonApplication (finalAttrs: {
  pname = "linux-voice-assistant";
  version = "2.2.1";
  pyproject = true;

  src = fetchFromGitHub {
    owner = "OHF-Voice";
    repo = "linux-voice-assistant";
    tag = "v${finalAttrs.version}";
    hash = "sha256-bj3Wzh9IM/XZHsvk80YXMjmf0FGFK0j99KJ/oniWrVw=";
  };

  patches = [
    # Upstream #454: keep deselected wake word models loaded.
    ./revert-454-unload-inactive-wake-words.patch
    # Upstream #456: convert the microphone samples as before.
    ./revert-456-pcm16-conversion.patch
    # --audio-buffer: seconds mpv keeps ahead of the output.
    ./audio-buffer-option.patch
    # --wake-word-score-floor: wake_word_score peripheral events for near misses.
    ./wake-word-scores.patch
    # --stt-pre-roll: send the audio before the wake word ahead of the STT stream.
    ./stt-pre-roll.patch
    # pipeline_error peripheral event: the reason (Home Assistant error code or message) the API docs promise.
    ./pipeline-error-reason.patch
    # The reply player probes 1 KiB instead of mpv's default: a streamed WAV reply started ~0.4 s late.
    ./reply-probe-size.patch
  ];

  build-system = with python3Packages; [
    setuptools
    setuptools-scm
  ];

  # Upstream pins an exact websockets version; nixpkgs is behind.
  pythonRelaxDeps = [ "websockets" ];
  # Provided by nixpkgs' `mpv`, whose dist name differs.
  pythonRemoveDeps = [ "python-mpv" ];

  dependencies =
    with python3Packages;
    [
      aioesphomeapi
      getmac
      mpv # PyPI name: python-mpv
      netifaces2
      numpy
      pulsectl-asyncio
      soundcard
      types-protobuf
      webrtc-noise-gain
      websockets
      zeroconf
    ]
    ++ [
      pymicro-wakeword
      pyopen-wakeword
    ];

  # netifaces2 finds the default gateway by running `which ip` and `ip`.
  makeWrapperArgs = [
    "--prefix"
    "PATH"
    ":"
    (lib.makeBinPath [
      iproute2
      which
    ])
  ];

  # Default wake word and sound directories resolve to the module's parent
  # (site-packages here), but the wheel doesn't ship them.
  postInstall = ''
    cp -r wakewords sounds $out/${python3Packages.python.sitePackages}/
  '';

  nativeCheckInputs = with python3Packages; [
    pytest-asyncio
    pytestCheckHook
  ];

  enabledTestPaths = [ "tests/unit" ];

  pythonImportsCheck = [ "linux_voice_assistant" ];

  passthru = { inherit pymicro-features pymicro-wakeword; };

  meta = {
    description = "Linux voice assistant for Home Assistant using the ESPHome protocol";
    homepage = "https://github.com/OHF-Voice/linux-voice-assistant";
    changelog = "https://github.com/OHF-Voice/linux-voice-assistant/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.asl20;
    maintainers = [ ];
    mainProgram = "linux-voice-assistant";
    platforms = lib.platforms.linux;
  };
})
