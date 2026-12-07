{
  lib,
  buildHomeAssistantComponent,
  fetchFromGitHub,
  home-assistant,
  runCommand,
  ruff,
}:
let
  dependencies = with home-assistant.python3Packages; [ rapidfuzz ];

  # Home Assistant itself as a library, for the tests against a real core.
  testPython = home-assistant.python3Packages.python.withPackages (
    ps:
    [
      (ps.toPythonModule home-assistant)
      ps.ical
      ps.home-assistant-frontend
      ps.pytest
      ps.pytest-asyncio
    ]
    ++ dependencies
  );

  runTests =
    src: name: command:
    runCommand "hass-grocery-categorize-${name}" { nativeBuildInputs = [ testPython ]; } ''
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
  domain = "grocery_categorize";
  version = "0.1.0";

  src = fetchFromGitHub {
    owner = "charludo";
    repo = "hass-grocery-categorize";
    tag = "v${finalAttrs.version}";
    hash = "sha256-B53DcHjgvzCahr37b5J0FoYP0w8XXm8N/+tKGPTCrBQ=";
  };

  inherit dependencies;

  passthru.tests = {
    ha = runTests finalAttrs.src "ha" ''
      python -m pytest -q -p no:cacheprovider -o filterwarnings= tests/core tests
    '';
    lint = runTests finalAttrs.src "lint" ''
      ${lib.getExe ruff} check .
      ${lib.getExe ruff} format --check .
    '';
  };

  meta = {
    description = "Sort a Home Assistant shopping list into supermarket sections, per store";
    homepage = "https://github.com/charludo/hass-grocery-categorize";
    changelog = "https://github.com/charludo/hass-grocery-categorize/releases/tag/v${finalAttrs.version}";
    license = lib.licenses.agpl3Only;
    maintainers = with lib.maintainers; [ charludo ];
  };
})
