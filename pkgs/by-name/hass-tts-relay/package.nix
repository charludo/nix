{
  lib,
  buildHomeAssistantComponent,
  ffmpeg-headless,
  fetchFromGitHub,
  home-assistant,
  runCommand,
  ruff,
}:
let
  # Home Assistant itself as a library, for the tests against a real core.
  testPython = home-assistant.python3Packages.python.withPackages (ps: [
    (ps.toPythonModule home-assistant)
    ps.pytest
    ps.pytest-asyncio
  ]);

  runTests =
    src: name: command:
    runCommand "hass-tts-relay-${name}"
      {
        nativeBuildInputs = [
          testPython
          ffmpeg-headless
        ];
      }
      ''
        cp -r ${src} work
        chmod -R u+w work
        cd work
        export HOME=$TMPDIR
        ${command}
        touch $out
      '';
in
buildHomeAssistantComponent (finalAttrs: {
  owner = "charludo";
  domain = "tts_relay";
  version = "0.2.0";

  src = fetchFromGitHub {
    owner = "charludo";
    repo = "hass-tts-relay";
    tag = "v${finalAttrs.version}";
    hash = "sha256-ntp6EdIEyT/xAO6dg8yiDKWS0Smayag8rhM4Go/IPy8=";
  };

  passthru.tests = {
    ha = runTests finalAttrs.src "ha" ''
      python -m pytest -q -p no:cacheprovider -o filterwarnings= tests
    '';
    lint = runTests finalAttrs.src "lint" ''
      ${lib.getExe ruff} check .
      ${lib.getExe ruff} format --check .
    '';
  };

  meta = {
    description = "Play Assist voice replies on a media player instead of the satellite";
    homepage = "https://github.com/charludo/hass-tts-relay";
    changelog = "https://github.com/charludo/hass-tts-relay/releases/tag/${finalAttrs.src.tag}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ charludo ];
  };
})
