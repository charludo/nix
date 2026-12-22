{
  lib,
  makeWrapper,
  python3,
  stdenvNoCC,
}:
let
  python = python3.withPackages (ps: [ ps.websockets ]);
in
stdenvNoCC.mkDerivation {
  pname = "ha-activation-log";
  version = "1";
  src = lib.fileset.toSource {
    root = ./.;
    fileset = lib.fileset.unions [
      ./ha_activation_log.py
      ./test_ha_activation_log.py
    ];
  };

  nativeBuildInputs = [ makeWrapper ];
  dontBuild = true;
  doCheck = true;
  checkPhase = ''
    runHook preCheck
    ${lib.getExe python} -m unittest -v test_ha_activation_log
    runHook postCheck
  '';
  installPhase = ''
    runHook preInstall
    install -D -m644 ha_activation_log.py $out/lib/ha-activation-log/ha_activation_log.py
    makeWrapper ${lib.getExe python} $out/bin/ha-activation-log \
      --add-flags $out/lib/ha-activation-log/ha_activation_log.py
    runHook postInstall
  '';

  meta.mainProgram = "ha-activation-log";
}
