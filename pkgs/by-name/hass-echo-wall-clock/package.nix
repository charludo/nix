{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
  home-assistant,
  runCommand,
  ruff,
}:
let
  dependencies = with home-assistant.python3Packages; [ dbus-fast ];

  # Home Assistant itself as a library, for the tests against a real core.
  testPython = home-assistant.python3Packages.python.withPackages (
    ps:
    [
      (ps.toPythonModule home-assistant)
      ps.pytest
      ps.pytest-asyncio
    ]
    ++ dependencies
  );

  runTests =
    src: name: command:
    runCommand "hass-echo-wall-clock-${name}" { nativeBuildInputs = [ testPython ]; } ''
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
  domain = "echo_wall_clock";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "charludo";
    repo = "hass-echo-wall-clock";
    tag = "v${finalAttrs.version}";
    hash = lib.fakeHash;
  };

  inherit dependencies;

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
    description = "Echo Wall Clock timers, alarms and reminders in Home Assistant, without an Echo";
    homepage = "https://github.com/charludo/hass-echo-wall-clock";
    changelog = "https://github.com/charludo/hass-echo-wall-clock/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ charludo ];
  };
})
