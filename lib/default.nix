{
  pkgsFor,
  inputs,
  outputs,
}:

let
  mkLib =
    nixpkgs:
    nixpkgs.lib.extend (
      self: _:
      let
        lib = self;
      in
      {
        ci = import ./ci.nix { inherit lib; };
        colors = import ./colors.nix { inherit lib; };
        ha =
          (import ./home-assistant.nix { inherit lib; })
          // (import ./ha-dashboard.nix { inherit lib; })
          // {
            voice = import ./ha-voice.nix { inherit lib; };
            remembrance = import ./ha-remembrance.nix { inherit lib; };
          };
        helpers = import ./helpers.nix { inherit lib; };
        mkConfigs = import ./mkConfigs.nix {
          inherit
            lib
            pkgsFor
            inputs
            outputs
            ;
        };
      }
      // inputs.home-manager.lib
    );
  lib = mkLib inputs.nixpkgs;
in
lib
