{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.hass.remembrance;
in
{
  options.hass.remembrance = {
    enable = lib.mkEnableOption "remembrance, central timers, reminders and alarms";

    settings = lib.mkOption {
      type = lib.types.attrsOf lib.types.anything;
      default = { };
      example = lib.literalExpression ''
        {
          calendar = {
            url = "!secret remembrance_caldav_url";
            username = "!secret remembrance_caldav_username";
            password = "!secret remembrance_caldav_password";
          };
          ring.timer = { interval = 20; limit = 120; };
          snooze_delay = 600;
        }
      '';
      description = "The `remembrance:` block in configuration.yaml (see the integration's README).";
    };
  };

  config = lib.mkIf cfg.enable {
    services.home-assistant.customComponents = [ pkgs.ours.hass-remembrance ];
    # `readLocation` is for the ring script only; Remembrance rejects unknown keys.
    services.home-assistant.config.remembrance =
      cfg.settings
      // lib.optionalAttrs (cfg.settings ? calendar) {
        calendar = removeAttrs cfg.settings.calendar [ "readLocation" ];
      }
      // lib.optionalAttrs (cfg.settings ? calendars) {
        calendars = map (c: removeAttrs c [ "readLocation" ]) cfg.settings.calendars;
      };
    services.home-assistant.config.logger.logs."custom_components.remembrance" = "debug";
  };
}
