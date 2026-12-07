{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
  home-assistant,
  radicale,
  runCommand,
  ruff,
}:
let
  # From Home Assistant's own package set, so they match what it runs with.
  dependencies = with home-assistant.python3Packages; [
    caldav
    icalendar
    recurring-ical-events
  ];

  # Home Assistant itself as a library, for the tests against a real core;
  # Radicale as the CalDAV server they talk to.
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
    runCommand "hass-remembrance-${name}"
      {
        nativeBuildInputs = [
          testPython
          radicale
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
  domain = "remembrance";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "charludo";
    repo = "hass-remembrance";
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
    description = "Timers, reminders and alarms for Home Assistant, kept in a CalDAV calendar";
    homepage = "https://github.com/charludo/hass-remembrance";
    changelog = "https://github.com/charludo/hass-remembrance/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ charludo ];
  };
})
