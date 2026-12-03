{
  lib,
  pkgs,
  config,
  private-settings,
  ...
}:
{
  imports = [
    ./common
    ./common/cli.nix
    ./common/desktop.nix
  ];
  home.hostname = "hub";
  agenix-rekey.pubkey = ../keys/zakalwe_age.pub;

  desktop = {
    bitwig = {
      enable = true;
      dataDir = "${config.xdg.userDirs.extraConfig.CREATIVITY}/Bitwig Studio";
    };
    darktable.enable = true;
    discord.enable = true;
    fcitx.enable = true;
    musescore.enable = true;
    pdfpc.enable = true;
  };
  cli = {
    claude-code = {
      enable = true;
      label = "private";
      profiles.claude-work.label = "work";
    };
    netrc.file = config.age.secrets.netrc.path;
    k9s.enable = true;
    rmpc.enable = true;
    tmux.enable = true;
  };

  fontProfiles.monospace.size = 13;

  home.packages = with pkgs; [
    teams-for-linux
    mattermost-desktop

    anki
    (symlinkJoin {
      name = "orca-slicer-${orca-slicer.version}-xwayland";
      paths = [
        (orca-slicer.override {
          glew = glew.override {
            enableEGL = false;
          };
        })
      ];
      nativeBuildInputs = [ makeWrapper ];
      postBuild = ''
        wrapProgram $out/bin/orca-slicer --set GDK_BACKEND x11
      '';
      meta = orca-slicer.meta // {
        mainProgram = "orca-slicer";
      };
    })
    freecad

    ours.nsenter
  ];

  # XDG dirs are (partly) symlinks to an external drive
  xdg.userDirs.extraConfig.CREATIVITY = "${config.home.homeDirectory}/Creativity";
  home.file = {
    "${config.xdg.userDirs.extraConfig.CREATIVITY}".source =
      config.lib.file.mkOutOfStoreSymlink "/media/Media/Kreatives";
    "${config.xdg.userDirs.documents}".source =
      config.lib.file.mkOutOfStoreSymlink "/media/Media/Dokumente";
    "${config.xdg.userDirs.music}".source = config.lib.file.mkOutOfStoreSymlink "/media/NAS/Musik";
    "${config.xdg.userDirs.pictures}".source = config.lib.file.mkOutOfStoreSymlink "/media/Media/Fotos";
    "${config.xdg.userDirs.videos}".source = config.lib.file.mkOutOfStoreSymlink "/media/Media/Videos";
  };

  inherit (private-settings) projects;
  nixvim.languages = {
    c.enable = false;
    godot.enable = false;
    haskell.enable = false;
    latex.enable = false;

    go.enable = true;
    python.enable = true;
    rust.enable = true;
    sql.enable = true;
    webdev.enable = true;
  };

  #  ------
  # | DP-2 |
  #  ------
  #  ------
  # | DP-3 |
  #  ------
  monitors = [
    {
      name = "DP-2";
      width = 2560;
      height = 1440;
      x = 0;
      y = 0;
      workspaces = [
        "1"
        "3"
        "5"
        "7"
        "9"
      ];
    }
    {
      name = "DP-3";
      width = 2560;
      height = 1440;
      x = 0;
      y = 1440;
      workspaces = [
        "2"
        "4"
        "6"
        "8"
        "10"
      ];
      primary = true;
    }
  ];
  defaultWallpaper = ./backgrounds/river.png;

  # convert wacom pad F13 (XF86Tools) to FreeCAD "fit all"
  wayland.windowManager.hyprland.settings.bind = [
    {
      _args = [
        "XF86Tools"
        (lib.generators.mkLuaInline "hl.dsp.exec_cmd(${
          lib.generators.toLua { } "${lib.getExe pkgs.wtype} v f"
        })")
      ];
    }
  ];

  programs.waybar.settings = {
    top = {
      margin = "15px 0px -5px 0px";
      layer = "top";
      position = "top";
      output = [ "DP-2" ];
      modules-left = [
        "clock"
        "custom/calendar"
        "custom/weather"
      ];
      modules-center = [ "hyprland/workspaces" ];
      modules-right = [
        "disk#home"
        "disk#nas"
        "cpu"
        "memory"
        "temperature"
        "battery"
        "custom/power"
      ];
      "hyprland/workspaces" = {
        tooltip = false;
        warp-on-scroll = false;
        all-outputs = false;
        format = "{icon}";
        format-icons = {
          default = "";
          urgent = "";
          active = "";
        };
        persistent-workspaces = {
          "1" = [ ];
          "3" = [ ];
          "5" = [ ];
          "7" = [ ];
          "9" = [ ];
        };
      };
    };

    bottom = {
      margin = "-5px 0px 15px 0px";
      layer = "top";
      position = "bottom";
      output = [ "DP-3" ];
      modules-left = [
        "bluetooth"
        "network#lan"
        "network#wifi"
      ];
      modules-center = [ "hyprland/workspaces" ];
      modules-right = [
        "pulseaudio/slider"
        "custom/playerctl"
        "custom/mail"
        "custom/lemmy"
        "custom/reddit"
        "tray"
      ];
      "hyprland/workspaces" = {
        tooltip = false;
        warp-on-scroll = false;
        all-outputs = false;
        format = "{icon}";
        format-icons = {
          default = "";
          urgent = "";
          active = "";
        };
        persistent-workspaces = {
          "2" = [ ];
          "4" = [ ];
          "6" = [ ];
          "8" = [ ];
          "10" = [ ];
        };
      };
    };
  };
}
