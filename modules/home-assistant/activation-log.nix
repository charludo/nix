{
  lib,
  config,
  pkgs,
  ...
}:
{
  options.hass.activationLog.enable = lib.mkEnableOption "logging assist pipeline runs of the `hass.ttsRelay` satellites from Home Assistant";

  config = lib.mkIf config.hass.activationLog.enable {
    assertions = [
      {
        assertion = config.hass.reconciler.enable;
        message = "hass.activationLog reads the token of hass.reconciler, which must be enabled";
      }
    ];

    systemd.services.ha-activation-log = {
      description = "Log assist pipeline runs of satellites from Home Assistant";
      after = [ "home-assistant.service" ];
      wants = [ "home-assistant.service" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        DynamicUser = true;
        LoadCredential = [ "token:${config.age.secrets.hass-reconciler-token.path}" ];
        StateDirectory = "ha-activation-log";
        Restart = "always";
        RestartSec = 10;
        ExecStart = lib.escapeShellArgs (
          [
            (lib.getExe pkgs.ours.ha-activation-log)
            "--token-file"
            "%d/token"
            "--dir"
            "%S/ha-activation-log"
          ]
          ++ lib.concatMap (s: [
            "--satellite"
            s
          ]) (lib.concatMap (r: r.satellites) config.hass.ttsRelay)
          # The ESP satellites announce device-detected wake words by display name only.
          ++ lib.concatMap (
            s:
            lib.concatLists (
              lib.mapAttrsToList (id: w: [
                "--wake-word"
                "${id}=${w.name}"
              ]) s.config.wakeWords
            )
          ) (lib.attrValues pkgs.ours.satellite-firmware.satellites)
        );
      };
    };
  };
}
