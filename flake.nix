{
  description = "Pakihöhle <3";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-unstable";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    nixvim.url = "github:nix-community/nixvim";

    snow.url = "github:charludo/snow";
    snow.inputs.nixpkgs.follows = "nixpkgs";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    jovian.url = "github:Jovian-Experiments/Jovian-NixOS";
    jovian.inputs.nixpkgs.follows = "nixpkgs";

    mailserver.url = "gitlab:simple-nixos-mailserver/nixos-mailserver";
    mailserver.inputs.nixpkgs.follows = "nixpkgs";

    agenix.url = "github:ryantm/agenix";
    agenix.inputs.nixpkgs.follows = "nixpkgs";
    agenix-rekey.url = "github:oddlama/agenix-rekey";
    agenix-rekey.inputs.nixpkgs.follows = "nixpkgs";

    mdbook.url = "github:pbar1/nix-mdbook";
    mdbook.inputs.nixpkgs.follows = "nixpkgs";

    nix-update-notifier.url = "github:asymmetric/nixpkgs-update-notifier";
    nix-update-notifier.inputs.nixpkgs.follows = "nixpkgs";

    plasma-manager.url = "github:pjones/plasma-manager";
    plasma-manager.inputs.nixpkgs.follows = "nixpkgs";
    plasma-manager.inputs.home-manager.follows = "home-manager";

    firefox-addons.url = "gitlab:rycee/nur-expressions?dir=pkgs/firefox-addons";
    firefox-addons.inputs.nixpkgs.follows = "nixpkgs";

    nix-colors.url = "github:misterio77/nix-colors";
    nix-flatpak.url = "github:gmodena/nix-flatpak/?ref=v0.4.1";
    nixos-hardware.url = "github:NixOS/nixos-hardware/master";

    eso-reshade.url = "github:charludo/eso-reshade";
    eso-reshade.inputs.nixpkgs.follows = "nixpkgs";
    idagio.url = "github:charludo/IDAGIO-Downloader-Rust-ver";
    idagio.inputs.nixpkgs.follows = "nixpkgs";

    hass-custom-integrations.url = "path:/home/charlotte/Projekte/hass-custom-integrations";
    hass-custom-integrations.inputs.nixpkgs.follows = "nixpkgs";
    # git+file, not path: only tracked files, never the local library data or build output.
    mallard.url = "git+file:///home/charlotte/Projekte/mallard";
    mallard.inputs.nixpkgs.follows = "nixpkgs";
    hass-mallard.url = "git+file:///home/charlotte/Projekte/hass-mallard";
    hass-mallard.flake = false;
    # Not published yet; pkgs/default.nix builds them from these checkouts.
    hass-duckling.url = "git+file:///home/charlotte/Projekte/hass-duckling";
    hass-duckling.flake = false;
    hass-grocery-categorize.url = "git+file:///home/charlotte/Projekte/hass-grocery-categorize?ref=structured-listing";
    hass-grocery-categorize.flake = false;
    hass-echo-wall-clock.url = "git+file:///home/charlotte/Projekte/hass-echo-wall-clock";
    hass-echo-wall-clock.flake = false;
    hass-remembrance.url = "git+file:///home/charlotte/Projekte/hass-remembrance";
    hass-remembrance.flake = false;
    hass-localized-forecast.url = "git+file:///home/charlotte/Projekte/hass-localized-forecast";
    hass-localized-forecast.flake = false;
    hass-closest-intent.url = "git+file:///home/charlotte/Projekte/hass-closest-intent?ref=feat/follow-up-turns";
    hass-closest-intent.flake = false;
    hass-tts-relay.url = "git+file:///home/charlotte/Projekte/hass-tts-relay?ref=feat/stop-announcements-only";
    hass-tts-relay.flake = false;
    # Fork with PT-P300BT support, until it is upstream.
    haos-labelprinter.url = "github:thatgoodpickle/haos-labelprinter";
    haos-labelprinter.flake = false;
    dwd-proxy.url = "path:./dwd-proxy";
    dwd-proxy.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    { self, nixpkgs, ... }@inputs:
    let
      inherit (self) outputs;
      system = "x86_64-linux";
      systems = [
        "x86_64-linux"
        "aarch64-linux"
      ];

      mkPkgs =
        system:
        import nixpkgs {
          inherit system;
          overlays = [
            (import ./overlays/nixpkgs.nix)
            (import ./overlays/ours.nix { inherit outputs; })
            inputs.agenix-rekey.overlays.default
            inputs.firefox-addons.overlays.default
          ];
          config = {
            allowUnfree = true;
            allowUnfreePredicate = _: true;
            permittedInsecurePackages = import ./overlays/insecure.nix;
          };
        };

      pkgsFor = nixpkgs.lib.genAttrs systems mkPkgs;
      pkgs = pkgsFor.${system};
      inherit (pkgs) lib;
      treefmtEval = inputs.treefmt-nix.lib.evalModule pkgs ./treefmt.nix;
    in
    {
      nixosConfigurations =
        builtins.listToAttrs [
          (lib.mkConfigs.nixos "hub" true [ inputs.nixos-hardware.nixosModules.gigabyte-b550 ])
          (lib.mkConfigs.nixos "excession" true [
            inputs.nixos-hardware.nixosModules.gigabyte-b550
            inputs.nix-flatpak.nixosModules.nix-flatpak
          ])

          (lib.mkConfigs.nixos "drone" true [ ])
          (lib.mkConfigs.nixos "eschaton" true [
            inputs.nixos-hardware.nixosModules.asus-battery
            inputs.nixos-hardware.nixosModules.common-pc-ssd
            inputs.nixos-hardware.nixosModules.common-cpu-intel
          ])
          (lib.mkConfigs.nixos "mallorca" true [ ])
          (lib.mkConfigs.nixos "steamdeck" true [
            inputs.nix-flatpak.nixosModules.nix-flatpak
            inputs.jovian.outputs.nixosModules.default
          ])

          (lib.mkConfigs.nixos "gsv" true [ inputs.mailserver.nixosModules.mailserver ])

          (lib.mkConfigs.nixos "desktop" true [ ])

          (lib.mkConfigs.satellite "satellite-wohnzimmer")
        ]
        // lib.mkConfigs.vms ./vms;

      homeConfigurations = builtins.listToAttrs [
        (lib.mkConfigs.home "charlotte" "hub" [ ])
        (lib.mkConfigs.home "charlotte" "excession" [ ])

        (lib.mkConfigs.home "charlotte" "drone" [ ])
        (lib.mkConfigs.home "charlotte" "eschaton" [ ])
        (lib.mkConfigs.home "charlotte" "mallorca" [ ])

        (lib.mkConfigs.home "charlotte" "CL-ROU" [ ])
        (lib.mkConfigs.home "marie" "CL-NIX-1" [ inputs.plasma-manager.homeModules.plasma-manager ])
        (lib.mkConfigs.home "marie" "CL-NIX-3" [ inputs.plasma-manager.homeModules.plasma-manager ])

        (lib.mkConfigs.home "marie" "desktop" [ ])
      ];

      packages = lib.genAttrs systems (
        system:
        import ./pkgs {
          inherit inputs;
          pkgs = pkgsFor.${system};
        }
      );
      lib = import ./lib { inherit inputs outputs pkgsFor; };

      devShells.${system} = pkgs.callPackages ./shells { };

      formatter.${system} = treefmtEval.config.build.wrapper;
      checks.${system}.formatting = treefmtEval.config.build.check self;

      nixvimModules.common = import ./modules/nixvim;
      nixosModules.common = import ./modules/nixos;
      homeModules.common = import ./modules/home-manager;

      agenix-rekey = inputs.agenix-rekey.configure {
        userFlake = self;
        inherit (self) nixosConfigurations homeConfigurations;
        collectHomeManagerConfigurations = true;
      };

      ci-builds = pkgs.writeText "output-matrix.json" (builtins.toJSON (lib.ci.allOutputs self system));
    };
}
