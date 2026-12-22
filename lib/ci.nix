{ lib, ... }:
rec {
  fromPackageOutputs =
    flake: system:
    lib.concatMap (kind: lib.collect lib.isDerivation (lib.attrByPath [ kind system ] { } flake)) [
      "packages"
      "checks"
      "devShells"
    ];

  # Variants that a package carries as attributes of its base derivation (nvim.go, satellite-firmware.buero): the
  # same program under the same name, unlike its src, stdenv or inputDerivation attributes.
  fromPackageVariants =
    flake: system:
    lib.concatMap (
      pkg:
      lib.filter (v: lib.isDerivation v && v.name == pkg.name) (
        lib.attrValues (removeAttrs pkg (pkg.outputs or [ ]))
      )
    ) (lib.filter lib.isDerivation (lib.attrValues (lib.attrByPath [ "packages" system ] { } flake)));

  nixosConfigurationsFor =
    flake: system:
    lib.filterAttrs (_: cfg: cfg.pkgs.stdenv.hostPlatform.system == system) flake.nixosConfigurations;

  fromNixosConfigurations =
    flake: system:
    lib.mapAttrs (_: cfg: cfg.config.system.build.toplevel) (nixosConfigurationsFor flake system);

  fromSnowConfigurations =
    flake: system: lib.mapAttrs (_: cfg: cfg.config.snow) (nixosConfigurationsFor flake system);

  allOutputs = flake: system: {
    nixosConfigurations = fromNixosConfigurations flake system;
    snow = fromSnowConfigurations flake system;
    packages = lib.unique (
      lib.concatMap (from: from flake system) [
        fromPackageOutputs
        fromPackageVariants
      ]
    );
  };
}
