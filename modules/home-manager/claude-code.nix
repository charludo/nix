{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.cli.claude-code;
  hmCfg = config.programs.claude-code;
  mainDir = hmCfg.configDir;
  languageEnabled = lang: lib.attrByPath [ lang "enable" ] false config.nixvim.languages;

  managedSkills =
    lib.optional (hmCfg.mcpServers != { } || hmCfg.lspServers != { }) "claude-code-home-manager"
    ++ lib.optionals (builtins.isAttrs hmCfg.plugins) (lib.attrNames hmCfg.plugins)
    ++ lib.optionals (builtins.isAttrs hmCfg.skills) (lib.attrNames hmCfg.skills);
in
{
  options.cli.claude-code = {
    enable = lib.mkEnableOption "Claude Code";

    label = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "Status line label for the main config directory.";
    };

    profiles = lib.mkOption {
      default = { };
      example = lib.literalExpression "{ claude-work = { }; }";
      description = ''
        Additional Claude Code profiles, each logged in to its own account.
        Global configuration is symlinked to the main config directory.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, ... }:
          {
            options = {
              configDir = lib.mkOption {
                type = lib.types.str;
                default = "${config.home.homeDirectory}/.${name}";
                defaultText = lib.literalExpression "\${config.home.homeDirectory}/.\${name}";
                description = "Directory holding this profile's login and account state.";
              };

              label = lib.mkOption {
                type = lib.types.str;
                default = name;
                description = "Status line label for this profile.";
              };

              sharedFiles = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [
                  "settings.json"
                  "CLAUDE.md"
                  "keybindings.json"
                ];
                description = "Files in the main config directory to share with this profile.";
              };

              sharedDirs = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [
                  "agents"
                  "commands"
                  "hooks"
                  "output-styles"
                  "rules"
                  "projects"
                ];
                description = "Directories in the main config directory to share with this profile.";
              };
            };
          }
        )
      );
    };
  };

  config = lib.mkIf cfg.enable {
    programs.claude-code = {
      enable = true;
      mutableSettings = true;

      settings.statusLine = {
        type = "command";
        command = lib.getExe (
          pkgs.writeShellApplication {
            name = "claude-statusline";
            runtimeInputs = [ pkgs.jq ];
            text = ''
              jq -j --arg label "''${CLAUDE_PROFILE_LABEL:-${cfg.label}}" \
                '"\u001b[1m[\($label)]\u001b[0m \(.model.display_name) · \(.workspace.current_dir | split("/") | last)"'
            '';
          }
        );
      };

      lspServers =
        lib.optionalAttrs (languageEnabled "go") {
          go = {
            command = lib.getExe pkgs.gopls;
            extensionToLanguage.".go" = "go";
          };
        }
        // lib.optionalAttrs (languageEnabled "rust") {
          rust = {
            command = lib.getExe pkgs.rust-analyzer;
            extensionToLanguage.".rs" = "rust";
          };
        }
        // lib.optionalAttrs (languageEnabled "python") {
          python = {
            command = lib.getExe' pkgs.basedpyright "basedpyright-langserver";
            args = [ "--stdio" ];
            extensionToLanguage = {
              ".py" = "python";
              ".pyi" = "python";
            };
          };
        }
        // {
          nix = {
            command = lib.getExe pkgs.nixd;
            extensionToLanguage.".nix" = "nix";
          };
        };
    };

    home.packages = lib.mapAttrsToList (
      name: profile:
      pkgs.writeShellScriptBin name ''
        export CLAUDE_CONFIG_DIR=${lib.escapeShellArg profile.configDir}
        export CLAUDE_PROFILE_LABEL=${lib.escapeShellArg profile.label}
        exec ${hmCfg.finalPackage}/bin/claude "$@"
      ''
    ) cfg.profiles;

    home.file = lib.mkMerge (
      lib.mapAttrsToList (
        _: profile:
        lib.listToAttrs (
          map (
            entry:
            lib.nameValuePair "${profile.configDir}/${entry}" {
              source = config.lib.file.mkOutOfStoreSymlink "${mainDir}/${entry}";
            }
          ) (profile.sharedFiles ++ profile.sharedDirs ++ map (skill: "skills/${skill}") managedSkills)
        )
      ) cfg.profiles
    );

    home.activation.claude-code-shared-dirs = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p ${
        lib.escapeShellArgs (
          lib.unique (
            lib.concatMap (profile: map (dir: "${mainDir}/${dir}") profile.sharedDirs) (
              lib.attrValues cfg.profiles
            )
          )
        )
      }
    '';
  };
}
