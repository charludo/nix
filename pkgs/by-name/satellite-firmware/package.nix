{
  lib,
  pkgs,
  callPackage,
  fetchFromGitHub,
  runCommand,
  writeText,
}:
let
  esphome = (callPackage ./esphome/package.nix { }).overridePythonAttrs (old: {
    patches = old.patches ++ [
      ./patches/0001-max-active-wake-words.patch
      ./patches/0002-stt-pre-roll.patch
    ];
  });

  yaml = import ./yaml.nix { inherit lib; };

  respeaker = fetchFromGitHub {
    owner = "formatBCE";
    repo = "Respeaker-ESPHome-integration";
    tag = "2026.12.6";
    hash = "sha256-/BBY3ZAGXh/yBoyiluVKorIXSTvDGs2H46S3RxLsefg=";
  };

  # `esphome config` needs every !secret; api_key has to be 32 base64 bytes.
  dummySecrets = writeText "secrets.yaml" (
    yaml.render {
      wifi_ssid = "dummy";
      wifi_password = "dummy-wifi-password";
      api_key = "AQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQEBAQE=";
    }
  );

  mkSatellite =
    modules:
    rendered
      (lib.evalModules {
        modules = [
          ./module/options.nix
          ./module/xvf3800.nix
        ]
        ++ modules;
        specialArgs = { inherit pkgs yaml respeaker; };
      }).config;
  rendered =
    config:
    if lib.all (a: a.assertion) config.assertions then
      {
        inherit config;
        yaml = writeText "${config.name}.yaml" (
          yaml.render (
            lib.recursiveUpdate config.esphomeConfig {
              esphome.project.version = builtins.substring 0 8 (
                builtins.hashString "sha256" (
                  builtins.unsafeDiscardStringContext (yaml.render config.esphomeConfig + esphome.outPath)
                )
              );
            }
          )
        );
      }
    else
      throw "satellite ${config.name}: ${
        lib.concatMapStringsSep "; " (a: a.message) (lib.filter (a: !a.assertion) config.assertions)
      }";

  fleet = import ./satellites.nix { inherit lib pkgs; };

  satellites =
    lib.mapAttrs
      (
        _: satellite:
        callPackage ./wrapper.nix {
          inherit esphome dummySecrets;
          inherit (satellite) yaml;
          passthru = {
            inherit (satellite) config yaml;
            tests.config =
              runCommand "${satellite.config.name}-config"
                {
                  nativeBuildInputs = [ esphome ];
                  inherit (satellite.config.esphomeConfig.respeaker_xvf3800.firmware) url;
                }
                ''
                  export HOME=$TMPDIR
                  install -m 0644 ${satellite.yaml} ${satellite.config.name}.yaml
                  install -m 0600 ${dummySecrets} secrets.yaml
                  # The component fetches the DSP blob while validating; offline it settles for the cached copy.
                  mkdir -p .esphome/respeaker_xvf3800
                  install -m 0644 ${respeaker}/respeaker_xvf3800_i2s_master_v1.1.0_48k.bin \
                    ".esphome/respeaker_xvf3800/$(printf %s "$url" | sha256sum | cut -c1-8)"
                  esphome config ${satellite.config.name}.yaml
                  touch $out
                '';
          };
        }
      )
      (
        lib.mapAttrs (
          name: satellite:
          mkSatellite [
            fleet.defaults
            satellite
            { name = lib.mkDefault "satellite-${name}"; }
          ]
        ) fleet.satellites
      );
in
callPackage ./wrapper.nix {
  inherit esphome dummySecrets;
  passthru = satellites // {
    inherit satellites;
    tests = import ./tests {
      inherit
        pkgs
        esphome
        yaml
        mkSatellite
        ;
    };
  };
}
