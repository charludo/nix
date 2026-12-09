{
  config,
  lib,
  pkgs,
  ...
}:
let
  inherit (config.lib.formats.rasi) mkLiteral;
  rofi-theme = {
    "*" = {
      bg-col = mkLiteral config.colors.palette.base00;
      bg-col-light = mkLiteral config.colors.palette.base00;
      border-col = mkLiteral config.colors.palette.base00;
      selected-col = mkLiteral config.colors.palette.base00;
      blue = mkLiteral config.colors.palette.base0D;
      fg-col = mkLiteral config.colors.palette.base05;
      fg-col2 = mkLiteral config.colors.palette.base08;
      grey = mkLiteral config.colors.palette.base03;

      font = "${config.fontProfiles.regular.family} 13";
    };

    element-text = {
      background-color = mkLiteral "inherit";
      text-color = mkLiteral "inherit";
    };

    element-icon = {
      background-color = mkLiteral "inherit";
      text-color = mkLiteral "inherit";
    };

    mode-switcher = {
      background-color = mkLiteral "inherit";
      text-color = mkLiteral "inherit";
    };

    window = {
      background-color = mkLiteral "rgba(0, 0, 0, 25%)";
      border = 0;
      fullscreen = true;
      padding = mkLiteral "calc(50% - 200px) calc(50% - 360px)";
    };

    mainbox = {
      border = 3;
      border-color = mkLiteral "@border-col";
      background-color = mkLiteral "@bg-col";
      border-radius = 15;
    };

    inputbar = {
      children = mkLiteral "[ prompt,entry ]";
      background-color = mkLiteral "@bg-col";
      border-radius = 5;
      padding = 2;
    };

    prompt = {
      background-color = mkLiteral "@blue";
      padding = 6;
      text-color = mkLiteral "@bg-col";
      border-radius = 10;
      margin = mkLiteral "20px 0px 0px 20px";
    };

    textbox-prompt-colon = {
      expand = false;
    };

    entry = {
      padding = 6;
      margin = mkLiteral "20px 0px 0px 10px";
      text-color = mkLiteral "@fg-col";
      background-color = mkLiteral "@bg-col";
    };

    listview = {
      border = mkLiteral "0px 0px 0px";
      padding = mkLiteral "6px 0px 0px";
      margin = mkLiteral "10px 0px 0px 20px";
      columns = 2;
      lines = 6;
      background-color = mkLiteral "@bg-col";
    };

    element = {
      padding = 5;
      background-color = mkLiteral "@bg-col";
      text-color = mkLiteral "@fg-col";
    };

    element-icon = {
      size = mkLiteral "25px";
    };

    "element selected" = {
      background-color = mkLiteral "@selected-col";
      text-color = mkLiteral "@fg-col2";
    };

    mode-switcher = {
      spacing = 0;
    };

    button = {
      padding = 10;
      background-color = mkLiteral "@bg-col-light";
      text-color = mkLiteral "@grey";
      vertical-align = mkLiteral "0.5";
      horizontal-align = mkLiteral "0.5";
      border = mkLiteral "0px 0px 4px 0px";
    };

    "button selected" = {
      background-color = mkLiteral "@bg-col";
      text-color = mkLiteral "@blue";
      border-color = mkLiteral "@blue";
    };

    message = {
      background-color = mkLiteral "@bg-col-light";
      margin = 2;
      padding = 2;
      border-radius = 5;
    };

    textbox = {
      padding = 6;
      margin = mkLiteral "20px 0px 0px 20px";
      text-color = mkLiteral "@blue";
      background-color = mkLiteral "@bg-col-light";
    };
  };

  rofi-cliphist = pkgs.writeShellApplication {
    name = "rofi-cliphist";
    runtimeInputs = [
      pkgs.cliphist
      pkgs.wl-clipboard
      pkgs.gawk
    ];
    text = # bash
      ''
        set +o pipefail
        set +o errexit
        set +o nounset

        tmp_dir="/tmp/cliphist"
        rm -rf "$tmp_dir"

        if [[ -n "$1" ]]; then
            cliphist decode <<<"$1" | wl-copy
            exit
        fi

        mkdir -p "$tmp_dir"

        read -r -d ''' prog <<EOF
        /^[0-9]+\s<meta http-equiv=/ { next }
        match(\$0, /^([0-9]+)\s(\[\[\s)?binary.*(jpg|jpeg|png|bmp)/, grp) {
          system("echo " grp[1] "\\\\\t | cliphist decode >$tmp_dir/"grp[1]"."grp[3])
          print \$0"\0icon\x1f$tmp_dir/"grp[1]"."grp[3]
          next
        }
        1
        EOF
        cliphist list | gawk "$prog"
      '';
  };

  rofi-screenshot = pkgs.writeShellApplication {
    name = "rofi-screenshot";
    runtimeInputs = [ pkgs.hyprshot ];
    text = # bash
      ''
        set +o nounset

        all=(monitorcopy monitorsave windowcopy windowsave regioncopy regionsave)

        declare -A texts
        texts[monitorcopy]="󱉧  Monitor (Copy)"
        texts[monitorsave]="  Monitor (Save)"
        texts[windowcopy]="󱉧  Window (Copy)"
        texts[windowsave]="  Window (Save)"
        texts[regioncopy]="󱉧  Region (Copy)"
        texts[regionsave]="  Region (Save)"

        declare -A actions
        actions[monitorcopy]="hyprshot -m output --clipboard-only"
        actions[monitorsave]="hyprshot -m output"
        actions[windowcopy]="hyprshot -m window --clipboard-only"
        actions[windowsave]="hyprshot -m window"
        actions[regioncopy]="hyprshot -m region --clipboard-only"
        actions[regionsave]="hyprshot -m region"

        function check_valid {
            shift 1
            for entry in "''${@}"
            do
                if [ -z "''${actions[$entry]+x}" ]
                then
                    echo "Invalid choice in $1: $entry" >&2
                    exit 1
                fi
            done
        }

        function write_message {
            echo -n "<span font_size=\"medium\">$1</span>"
        }

        function print_selection {
            echo -e "$1" | read -r -d ''' entry; echo "echo $entry"
        }

        declare -A messages
        for entry in "''${all[@]}"
        do
            messages[$entry]="''${texts[$entry]^}"
        done

        echo -e "\0no-custom\x1ftrue"
        echo -e "\0markup-rows\x1ftrue"

        if [ -z "$1" ]
        then
            for entry in "''${all[@]}"
            do
                echo -e "''${messages[$entry]}"
            done
        else
            for entry in "''${all[@]}"
            do
                if [ "$1" = "''${messages[$entry]}" ]
                then
                    # shellcheck disable=SC1065
                    coproc ( ''${actions[$entry]}  > /dev/null  2>&1 )
                    exit 0
                fi
            done
            echo "Invalid selection: $1" >&2
            exit 1
        fi
      '';
  };
  rofi-screencapture = pkgs.writeShellApplication {
    name = "rofi-screencapture";
    runtimeInputs = [
      config.wayland.windowManager.hyprland.package
      pkgs.gpu-screen-recorder
      pkgs.jq
      pkgs.slurp
    ];
    excludeShellChecks = [ "SC2329" ];
    text = # bash
      ''
        set +o nounset

        directory="''${ROFI_SCREENCAPTURE_DIR:-''${XDG_VIDEOS_DIR:-$HOME/Videos}/Screencaptures}"
        audio_file="''${XDG_STATE_HOME:-$HOME/.local/state}/rofi-screencapture/audio"
        socket="$XDG_RUNTIME_DIR/rofi-screencapture.sock"

        audio_modes=(off desktop mic both)
        declare -A audio_sources=(
          [desktop]="default_output"
          [mic]="default_input"
          [both]="default_output|default_input"
        )
        audio=$(cat "$audio_file" 2> /dev/null || true)
        case "$audio" in
            desktop | mic | both) ;;
            *) audio=off ;;
        esac

        record() {
            mkdir -p "$directory"
            local args=(-c mkv -o "$directory/$(date '+%Y-%m-%d %H:%M:%S').mkv" -ipc "$socket" "$@")
            [ "$audio" = off ] || args+=(-a "''${audio_sources[$audio]}")
            gpu-screen-recorder "''${args[@]}"
        }
        record_monitor() {
            local output
            output=$(slurp -o -f '%o') || return 0
            record -w "$output"
        }
        record_region() {
            local region
            region=$(slurp -f '%wx%h+%x+%y') || return 0
            record -w region -region "$region"
        }
        record_window() {
            local workspaces region
            workspaces=$(hyprctl monitors -j | jq -c 'map(.activeWorkspace.id)')
            region=$(
                hyprctl clients -j \
                    | jq -r --argjson ws "$workspaces" \
                        '.[] | select(.workspace.id as $id | $ws | index($id)) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"' \
                    | slurp -r -f '%wx%h+%x+%y'
            ) || return 0
            record -w region -region "$region"
        }
        save() {
            gsr-cli -ipc "$socket" stop
        }
        resume() {
            gsr-cli -ipc "$socket" set-paused false
        }
        cancel() {
            rm -f "$(gsr-cli -ipc "$socket" stop)"
        }
        cycle_audio() {
            local i
            for i in "''${!audio_modes[@]}"
            do
                if [ "''${audio_modes[$i]}" = "$audio" ]
                then
                    audio=''${audio_modes[$(( (i + 1) % ''${#audio_modes[@]} ))]}
                    break
                fi
            done
            mkdir -p "$(dirname "$audio_file")"
            echo "$audio" > "$audio_file"
        }

        if gsr-cli -ipc "$socket" status > /dev/null 2>&1
        then
            all=(save resume cancel)
        else
            all=(monitor window region audio)
        fi

        declare -A texts
        texts[audio]="󰕾  Audio: $audio"
        texts[monitor]="󰿎  Monitor"
        texts[window]="󰿎  Window"
        texts[region]="󰿎  Region"
        texts[save]="  Save Recording"
        texts[resume]="󰐊  Resume Recording"
        texts[cancel]="󰜺  Cancel Recording"

        declare -A actions
        actions[monitor]="record_monitor"
        actions[window]="record_window"
        actions[region]="record_region"
        actions[save]="save"
        actions[resume]="resume"
        actions[cancel]="cancel"

        print_menu() {
            local entry
            for entry in "''${all[@]}"
            do
                echo "''${texts[$entry]}"
            done
        }

        echo -e "\0no-custom\x1ftrue"

        if [ -z "$1" ]
        then
            print_menu
            exit 0
        fi

        for entry in "''${all[@]}"
        do
            if [ "$1" = "''${texts[$entry]}" ]
            then
                if [ "$entry" = audio ]
                then
                    cycle_audio
                    texts[audio]="󰕾  Audio: $audio"
                    echo -e "\0keep-selection\x1ftrue"
                    print_menu
                else
                    # shellcheck disable=SC1065
                    coproc ( "''${actions[$entry]}" > /dev/null 2>&1 )
                fi
                exit 0
            fi
        done
        echo "Invalid selection: $1" >&2
        exit 1
      '';
  };
  rofi-screen-menu = pkgs.writeShellApplication {
    name = "rofi-screen-menu";
    runtimeInputs = [
      config.programs.rofi.finalPackage
      pkgs.gpu-screen-recorder
    ];
    text = # bash
      ''
        show=screenshot
        if gsr-cli -ipc "$XDG_RUNTIME_DIR/rofi-screencapture.sock" set-paused true > /dev/null 2>&1
        then
            show=screencapture
        fi
        exec rofi -modi "screenshot:rofi-screenshot,screencapture:rofi-screencapture" -show "$show"
      '';
  };
  rofi-projects = pkgs.writeShellApplication {
    name = "rofi-projects";
    runtimeInputs = [
      config.wayland.windowManager.hyprland.package
      pkgs.jq
    ];
    text = # bash
      ''
        set +o nounset

        all=(${builtins.concatStringsSep " " (map (entry: entry.name) config.projects)})

        declare -A extra_commands=(
          ${builtins.concatStringsSep "\n  " (
            map (entry: "[${lib.escapeShellArg entry.name}]=${lib.escapeShellArg entry.extraTerminalCommand}") (
              builtins.filter (entry: entry.extraTerminalCommand != null) config.projects
            )
          )}
        )

        echo -e "\0no-custom\x1ftrue"
        echo -e "\0markup-rows\x1ftrue"
        echo -e "\0use-hot-keys\x1ftrue"

        if [ -z "$1" ]
        then
            for entry in "''${all[@]}"
            do
                echo -e "''${entry}"
            done
        else
            for entry in "''${all[@]}"
            do
                if [ "$1" = "''${entry}" ]
                then
                    dir="${config.xdg.userDirs.extraConfig.PROJECTS}/''${entry}"
                    # shellcheck disable=SC1065
                    coproc (
                      ${config.home.sessionVariables.TERMINAL} --working-directory "$dir" -e direnv exec . nvim &
                      main=$!
                      if [ "$ROFI_RETV" = 10 ] && [ -n "''${extra_commands[$entry]}" ]
                      then
                        for _ in $(seq 100)
                        do
                          hyprctl clients -j | jq -e --argjson pid "$main" 'any(.pid == $pid)' > /dev/null && break
                          sleep 0.05
                        done
                        ${config.home.sessionVariables.TERMINAL} -e ${lib.getExe config.programs.tmux.package} new-session -A -s "$entry" -c "$dir" direnv exec . bash -c "''${extra_commands[$entry]}" &
                      fi
                      wait
                    )
                    exit 0
                fi
            done
            echo "Invalid selection: $1" >&2
            exit 1
        fi
      '';
  };
in
{
  home.packages = [
    rofi-cliphist
    rofi-screenshot
    rofi-screencapture
    rofi-screen-menu
    rofi-projects

    pkgs.cliphist
    pkgs.rofi-rbw
    pkgs.rofi-emoji
    pkgs.rofi-systemd
    pkgs.rofi-power-menu
  ];

  programs.rofi = {
    enable = true;
    plugins = [
      pkgs.rofi-power-menu
      pkgs.rofi-emoji
    ];
    theme = rofi-theme;
    settings = {
      font = "${config.fontProfiles.regular.family} 13";
      terminal = "${config.home.sessionVariables.TERMINAL}";
      location = 0; # "center"
      icon-theme = "${config.iconsProfile.name}       ";
      show-icons = true;
      drun-display-format = "{icon} {name}";
      disable-history = false;
      hide-scrollbar = true;
      display-drun = " 󰀻  Apps   ";
      display-run = "   Run ";
      display-network = " 󰤨  Network";
      display-ssh = "    SSH   ";
      display-emoji = "    Emoji   ";
      display-filebrowser = "    Files   ";
      display-clipboard = " 󱣹  Clipboard   ";
      display-power-menu = " 󰐥  Power   ";
      display-screenshot = " 󰹑   Screenshot   ";
      display-screencapture = "    Screencapture   ";
      display-projects = "    Projects   ";
      sidebar-mode = true;
      parse-known-hosts = false;
      kb-mode-next = "Alt+Right,Control+Tab";
      kb-mode-previous = "Alt+Left,Control+ISO_Left_Tab";
      kb-custom-1 = "Alt+Return";
      kb-row-select = "";
    };
  };
}
