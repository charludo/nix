{
  lib,
  buildHomeAssistantComponent,
  home-assistant,
  duckling,
  runCommand,
  ruff,
}:
let
  # Developed in this repo for now; moves to its own repo once it settles.
  src = lib.fileset.toSource {
    root = ../../../hass-duckling;
    fileset = lib.fileset.difference ../../../hass-duckling (
      lib.fileset.fileFilter (f: f.hasExt "pyc") ../../../hass-duckling
    );
  };

  # Home Assistant itself as a library, for the tests against a real core.
  testPython = home-assistant.python3Packages.python.withPackages (ps: [
    (ps.toPythonModule home-assistant)
    ps.pytest
    ps.pytest-asyncio
  ]);

  runTests =
    name: command:
    runCommand "hass-duckling-${name}"
      {
        nativeBuildInputs = [
          testPython
          duckling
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
buildHomeAssistantComponent {
  owner = "charludo";
  domain = "duckling";
  version = "0.1.0";
  inherit src;

  passthru.tests = {
    # The time readers, against recorded Duckling answers.
    unit = runTests "unit" "python -m pytest -q -p no:cacheprovider tests";
    # The services on a real Home Assistant core and a real Duckling.
    ha = runTests "ha" ''
      cd tests_ha
      python -m pytest -q -p no:cacheprovider -o asyncio_mode=auto -o filterwarnings= .
    '';
    lint = runTests "lint" ''
      ${lib.getExe ruff} check .
      ${lib.getExe ruff} format --check .
    '';
  };

  meta = {
    description = "Duckling's readings of times, durations and numbers as Home Assistant services";
    license = lib.licenses.agpl3Only;
  };
}
