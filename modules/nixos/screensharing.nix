{
  config,
  lib,
  pkgs,
  ...
}:

with lib;
let
  cfg = config.screensharing;
in
{
  options.screensharing = {
    enable = lib.mkEnableOption "everything necessary to get screensharing working under wayland";
  };

  config = mkIf cfg.enable {
    programs.gpu-screen-recorder.enable = true;

    xdg.portal = {
      enable = true;
      wlr = {
        enable = true;
        settings = {
          screencast = {
            chooser_type = "simple";
            chooser_cmd = "${lib.getExe pkgs.slurp} -f %o -ro";
          };
        };
      };
      config.common.default = [ "hyprland" ];
      extraPortals = with pkgs; [
        xdg-desktop-portal-wlr
        xdg-desktop-portal-hyprland
      ];
    };
  };
}
