{
  lib,
  buildHomeAssistantComponent,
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
    runCommand "hass-duckling-${name}" { nativeBuildInputs = [ testPython ]; } ''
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
  domain = "duckling";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "charludo";
    repo = "hass-duckling";
    tag = "v${finalAttrs.version}";
    hash = lib.fakeHash;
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
    description = "Duckling's readings of times, durations and numbers as Home Assistant actions";
    homepage = "https://github.com/charludo/hass-duckling";
    changelog = "https://github.com/charludo/hass-duckling/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ charludo ];
  };
})
