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
  nvim = callPackage ./by-name/nvim/package.nix {
    inherit (inputs) nixvim;
  };

  hass-tts-relay = callPackage ./by-name/hass-tts-relay/package.nix {
    src = inputs.hass-tts-relay;
  };

  hass-remembrance = callPackage ./by-name/hass-remembrance/package.nix {
    inherit (basePackages) duckling;
  };

  home-assistant =
    basePackages.home-assistant
    // {
      custom-components = basePackages.home-assistant.custom-components // {
        brother_ptouch = callPackage ./by-name/home-assistant/custom-components/brother-ptouch.nix {
          src = inputs.haos-labelprinter;
        };
        # nixpkgs' package, built from the local checkout.
        closest_intent = pkgs.home-assistant-custom-components.closest_intent.overrideAttrs {
          src = inputs.hass-closest-intent;
        };
      };
    }
    // inputs.hass-custom-integrations.packages.${pkgs.stdenv.hostPlatform.system};
}
