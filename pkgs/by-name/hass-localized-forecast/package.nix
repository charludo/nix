{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
  home-assistant,
  nodejs,
  runCommand,
  ruff,
}:
let
  # Home Assistant itself as a library, for the tests against a real core.
  testPython = home-assistant.python3Packages.python.withPackages (ps: [
    (ps.toPythonModule home-assistant)
    ps.home-assistant-frontend
    ps.pytest
    ps.pytest-asyncio
  ]);

  runTests =
    src: name: command:
    runCommand "hass-localized-forecast-${name}" { nativeBuildInputs = [ testPython ]; } ''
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
  domain = "localized_forecast";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "charludo";
    repo = "hass-localized-forecast";
    tag = "v${finalAttrs.version}";
    hash = lib.fakeHash;
  };

  # Upstream requires Home Assistant 2026.11, which added the weather service's
  # argument constants. Drop once this config runs 2026.11.
  patches = [ ./home-assistant-2026.10.patch ];

  passthru.tests = {
    ha = runTests finalAttrs.src "ha" ''
      python -m pytest -q -p no:cacheprovider -o filterwarnings= tests/core tests
    '';
    frontend = runTests finalAttrs.src "frontend" ''
      ${lib.getExe nodejs} --check custom_components/localized_forecast/frontend/localized-forecast-panel.js
    '';
    lint = runTests finalAttrs.src "lint" ''
      ${lib.getExe ruff} check .
      ${lib.getExe ruff} format --check .
    '';
  };

  meta = {
    description = "Hourly forecasts for your own location, routed to whichever source has been most accurate there";
    homepage = "https://github.com/charludo/hass-localized-forecast";
    changelog = "https://github.com/charludo/hass-localized-forecast/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ charludo ];
  };
})
