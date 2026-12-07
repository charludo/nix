{
  inputs,
  pkgs,
}:
let
  inherit (pkgs) lib;
  callPackage = lib.callPackageWith pkgs;
  basePackages = lib.packagesFromDirectoryRecursive {
    callPackage = lib.callPackageWith pkgs;
    directory = ./by-name;
  };
in
basePackages
// {
  # Built from the local checkouts until v0.1.0 is on GitHub; then drop these
  # four lines and their flake inputs, and fill in the packages' hashes.
  hass-duckling = basePackages.hass-duckling.overrideAttrs { src = inputs.hass-duckling; };
  hass-echo-wall-clock = basePackages.hass-echo-wall-clock.overrideAttrs {
    src = inputs.hass-echo-wall-clock;
  };
  hass-grocery-categorize = basePackages.hass-grocery-categorize.overrideAttrs {
    src = inputs.hass-grocery-categorize;
  };
  hass-remembrance = basePackages.hass-remembrance.overrideAttrs { src = inputs.hass-remembrance; };

  nvim = callPackage ./by-name/nvim/package.nix {
    inherit (inputs) nixvim;
  };

  home-assistant =
    basePackages.home-assistant
    // {
      custom-components = basePackages.home-assistant.custom-components // {
        brother_ptouch = callPackage ./by-name/home-assistant/custom-components/brother-ptouch.nix {
          src = inputs.haos-labelprinter;
        };
        # nixpkgs has 0.2.1; remembrance's alarm sentences ("Wecker werktags um 7") need 0.3.0.
        closest_intent = pkgs.home-assistant-custom-components.closest_intent.overrideAttrs rec {
          version = "0.3.0";
          src = pkgs.fetchFromGitHub {
            owner = "charludo";
            repo = "hass-closest-intent";
            tag = "v${version}";
            hash = "sha256-Dgq/e+/a8dZNPV8OTOblNYwb3gqkrpUvZ2bC18/RzpI=";
          };
        };
      };
    }
    // inputs.hass-custom-integrations.packages.${pkgs.stdenv.hostPlatform.system};
}
