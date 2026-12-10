{ config, lib, ... }:
let
  cfg = config.desktop.thunderbird;
in
{
  options.desktop.thunderbird.enable = lib.mkEnableOption "Thunderbird";
  options.desktop.thunderbird.profileName = lib.mkOption {
    type = lib.types.str;
    description = "name of the profile to use";
  };

  options.desktop.thunderbird.languagePacks = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ "en-US" ];
    description = "Language packs to install and activate.";
  };

  options.desktop.thunderbird.extensions = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = { };
    example = {
      "addoncompatibility@opto.one" = "addon-compatibility-check";
    };
    description = ''
      Extensions to force-install via enterprise policy.
      Key is extension ID, value is its addons.thunderbird.net slug.
    '';
  };

  options.desktop.thunderbird.hiddenCalendars = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    example = [ "Home Assistant" ];
    description = ''
      Names of calendar accounts (keys of `accounts.calendar.accounts`) whose events are by default hidden in the calendar pane.
    '';
  };

  options.desktop.thunderbird.calendarCategories = lib.mkOption {
    type = lib.types.attrsOf (lib.types.nullOr lib.types.str);
    default = {
      "Remembrance Reminder" = "#235ac5";
      "Remembrance Alarm" = "#18bcf2";
      "Wohnzimmer" = null;
      "Büro" = null;
    };
    description = ''
      Calendar categories offered by Thunderbird, replacing its defaults, mapped to their colour or null.
    '';
  };

  options.accounts.calendar.accounts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options.hidden = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = "whether to add this calendar to `desktop.thunderbird.hiddenCalendars`";
        };
      }
    );
  };

  config = lib.mkIf cfg.enable {
    programs.thunderbird = {
      enable = true;
      inherit (cfg) languagePacks;

      policies = {
        ExtensionSettings = lib.mapAttrs (_: slug: {
          installation_mode = "normal_installed";
          install_url = "https://addons.thunderbird.net/thunderbird/downloads/latest/${slug}/latest.xpi";
        }) cfg.extensions;

        DisableTelemetry = true;
      };

      profiles.${cfg.profileName} = {
        isDefault = true;
        settings = {
          "calendar.week.start" = 1;
          "intl.regional_prefs.use_os_locales" = true;
          "mailnews.default_sort_order" = 2;
          "mailnews.default_sort_type" = 18;
          "mailnews.default_news_sort_order" = 2;
          "mailnews.default_news_sort_type" = 18;
          "browser.display.background_color" = config.colors.palette.base00;
          "browser.display.foreground_color" = config.colors.palette.base04;
          "browser.display.document_color_use" = 2;
          "browser.anchor_color" = config.colors.palette.base0D;
          "browser.visited_color" = config.colors.palette.base0E;
          "font.name.serif.x-western" = "${config.fontProfiles.regular.family}";
          "font.name.sans-serif.x-western" = "${config.fontProfiles.regular.family}";
          "mailnews.oauth.useExternalBrowser" = false;
          "mailnews.start_page.enabled" = false;
          "mail.chat.enabled" = false;
          "mail.spam.markAsReadOnSpam" = true;
          "extensions.autoDisableScopes" = 14; # allows auto-enable profile-scope extensions
          "mail.compose.catchAllHeaders" = "x-original-to, envelope-to, to, cc"; # delivered-to throws this off for us
          "mail.openpgp.allow_external_gnupg" = true;
          "mail.openpgp.fetch_pubkeys_from_gnupg" = true;
          "mailnews.default_news_view_flags" = 0;
          "mailnews.default_view_flags" = 0;
          "toolkit.legacyUserProfileCustomizations.stylesheets" = true; # enable the userChrome below
          "extensions.webextensions.uuids" =
            "{\"default-theme@mozilla.org\":\"2115b3dd-e066-41ea-844d-2c5019d120d9\",\"{a62ef8ec-5fdc-40c2-873c-223b8a6925cc}\":\"ac20100e-09a8-418a-8a8d-53387f57cc59\"}";
          "extensions.webextensions.ExtensionStorageIDB.migrated.{a62ef8ec-5fdc-40c2-873c-223b8a6925cc}" =
            true;
          "spellchecker.dictionary" = "en-US,de-DE";
          "calendar.paste.intoSelectedCalendar" = true;
        }
        // lib.optionalAttrs (cfg.calendarCategories != { }) {
          "calendar.categories.names" = lib.concatStringsSep "," (lib.attrNames cfg.calendarCategories);
        }
        // lib.mapAttrs' (
          name: color:
          lib.nameValuePair "calendar.category.color.${lib.replaceStrings [ " " ] [ "_" ] (lib.toLower name)}" color
        ) (lib.filterAttrs (_: color: color != null) cfg.calendarCategories);
        # Home Manager sets calendar-main-in-composite to true after `settings`.
        extraConfig = lib.concatMapStrings (name: ''
          user_pref("calendar.registry.calendar_${builtins.hashString "sha256" name}.calendar-main-in-composite", false);
        '') cfg.hiddenCalendars;
        userChrome = # css
          ''
            /* ul li ul li ul li div.container span.folder-count-badge.unread-count { */
              /* display:none !important; */
            /* } */
            #chatButton, #tasksButton, #today-pane-panel {
              display:none;
            }

            :root {
              @media not (forced-colors) {
                --tree-view-bg: var(--layout-background-0) !important;
              };
            };
          '';
      };
    };

    home.file.".thunderbird/${config.home.username}/xulstore.json" = {
      force = true;
      text = ''
        {
          "chrome://messenger/content/messenger.xhtml":{
            "toolbar-menubar":{
              "autohide":"true"
            },
            "today-pane-splitter":{
              "hidden":"true"
            },
            "today-none-box":{
              "collapsed":"true"
            },
            "today-minimonth-box":{
              "collapsed":"true"
            },
            "todo-tab-panel":{
              "collapsed":"true"
            },
            "folderTree":{
              "mode":"all"
            },
            "quickFilterBar":{
              "collapsed":"true"
            },
            "messagepaneboxwrapper":{
              "collapsed":"false"
            },
            "threadPane":{
              "view":"table"
            },
            "agenda-panel":{
              "collapsed":"-moz-missing\n",
              "collapsedinmodes":"calendar"
            },
            "mini-day-box":{
              "collapsed":"-moz-missing\n"
            },
            "view-box":{
              "selectedIndex":"1"
            },
            "bottom-events-box":{
              "hidden":"true"
            },
            "calendar_show_unifinder_command":{
              "checked":"false"
            },
            "calendar-view-splitter":{
              "hidden":"true"
            },
            "folderPaneHeaderBar":{
              "hidden":"false"
            },
            "spacesToolbar":{
              "hidden":"false"
            },
            "threadPaneHeader":{
              "hidden":"true"
            }
          },
          "about:preferences":{
            "paneDeck":{
              "lastSelected":"paneGeneral"
            }
          }
        }
      '';
    };

    # https://bugzilla.mozilla.org/show_bug.cgi?id=2007074
    home.file.".hidden".text = ''
      Thunderbird
      thunderbird
    '';
  };
}
