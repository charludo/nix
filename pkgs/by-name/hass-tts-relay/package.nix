{
  lib,
  buildHomeAssistantComponent,
  home-assistant,
  runCommand,
  ruff,
  # The local checkout, a flake input (see pkgs/default.nix).
  src,
}:
let

  # Home Assistant itself as a library, for the tests against a real core.
  testPython = home-assistant.python3Packages.python.withPackages (ps: [
    (ps.toPythonModule home-assistant)
    ps.pytest
    ps.pytest-asyncio
  ]);

  runTests =
    name: command:
    runCommand "hass-tts-relay-${name}" { nativeBuildInputs = [ testPython ]; } ''
      cp -r ${src} work
      chmod -R u+w work
      cd work
      export HOME=$TMPDIR
      ${command}
      touch $out
    '';
in
buildHomeAssistantComponent {
  owner = "charludo";
  domain = "tts_relay";
  version = "0.1.0";
  inherit src;

  passthru.tests = {
    ha = runTests "ha" ''
      python -m pytest -q -p no:cacheprovider -o filterwarnings= tests
    '';
    lint = runTests "lint" ''
      ${lib.getExe ruff} check .
      ${lib.getExe ruff} format --check .
    '';
  };

  meta = {
    description = "Play Assist voice replies on a media player instead of the satellite";
    license = lib.licenses.agpl3Only;
  };
}
