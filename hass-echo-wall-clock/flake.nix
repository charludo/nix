{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs =
    {
      self,
      nixpkgs,
      flake-utils,
    }:
    flake-utils.lib.eachDefaultSystem (
      system:
      let
        pkgs = nixpkgs.legacyPackages.${system};

        # Home Assistant itself as a library: the tests run against a real core.
        pythonEnv = pkgs.home-assistant.python3Packages.python.withPackages (ps: [
          (ps.toPythonModule pkgs.home-assistant)
          ps.dbus-fast
          ps.pytest
          ps.pytest-asyncio
        ]);

        devTools = with pkgs; [ ruff ];

        fmtTools = with pkgs; [
          treefmt
          nixfmt
          taplo
          ruff
          python3Packages.mdformat
          prettier
        ];
      in
      {
        devShells.default = pkgs.mkShell {
          name = "echo-wall-clock-dev";
          packages = [ pythonEnv ] ++ devTools ++ fmtTools;
        };

        # `nix flake check` runs the test suite in a sandbox. CI can
        # call this directly without needing a separate test runner.
        checks = {
          tests =
            pkgs.runCommand "echo-wall-clock-tests"
              {
                nativeBuildInputs = [ pythonEnv ];
                src = self;
              }
              ''
                cp -r $src/. ./work
                chmod -R u+w ./work
                cd ./work
                export HOME="$TMPDIR"
                ${pkgs.lib.getExe' pythonEnv "pytest"} tests -v -p no:cacheprovider
                cd tests_ha
                # Home Assistant's own deprecation warnings aren't ours to fix.
                ${pkgs.lib.getExe' pythonEnv "pytest"} . -v -p no:cacheprovider -o asyncio_mode=auto -o filterwarnings=
                touch $out
              '';

          lint =
            pkgs.runCommand "echo-wall-clock-lint"
              {
                nativeBuildInputs = [ pkgs.ruff ];
                src = self;
              }
              ''
                cp -r $src/. ./work
                chmod -R u+w ./work
                cd ./work
                export RUFF_CACHE_DIR="$TMPDIR/ruff-cache"
                ${pkgs.lib.getExe pkgs.ruff} check .
                ${pkgs.lib.getExe pkgs.ruff} format --check .
                touch $out
              '';

          fmt =
            pkgs.runCommand "echo-wall-clock-fmt"
              {
                nativeBuildInputs = fmtTools;
                src = self;
              }
              ''
                cp -r $src/. ./work
                chmod -R u+w ./work
                cd ./work
                export HOME="$TMPDIR"
                treefmt --ci --no-cache
                touch $out
              '';
        };

        # `nix fmt` runs treefmt across all configured file types.
        formatter = pkgs.writeShellApplication {
          name = "treefmt";
          runtimeInputs = fmtTools;
          text = ''exec treefmt "$@"'';
        };
      }
    );
}
