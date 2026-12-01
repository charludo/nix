{
  config,
  lib,
  pkgs,
  ...
}:
let
  cfg = config.services.duckling;
in
{
  # Instead of nixpkgs' module, which runs the Hackage release (2020, marked
  # broken) on all interfaces; its ExecStart breaks evaluation even overridden.
  disabledModules = [ "services/misc/duckling.nix" ];

  options.services.duckling = {
    enable = lib.mkEnableOption "Duckling, a server that reads times, durations and numbers in text";

    port = lib.mkOption {
      type = lib.types.port;
      default = 8732;
      description = "Port Duckling listens on.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.ours.duckling;
      defaultText = lib.literalExpression "pkgs.ours.duckling";
      description = "Duckling, with its HTTP server `duckling-example-exe`.";
    };

    address = lib.mkOption {
      type = lib.types.str;
      default = "127.0.0.1";
      description = "Address Duckling listens on.";
    };

    url = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "http://${cfg.address}:${toString cfg.port}";
      description = "Duckling's base URL (`POST <url>/parse`).";
    };
  };

  config = lib.mkIf cfg.enable {
    systemd.services.duckling = {
      description = "Duckling, times and durations in text";
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = lib.escapeShellArgs [
          (lib.getExe' cfg.package "duckling-example-exe")
          "--address"
          cfg.address
          "--port"
          (toString cfg.port)
          "--no-access-log"
          "--no-error-log"
        ];
        DynamicUser = true;
        # It writes its logs to the working directory.
        RuntimeDirectory = "duckling";
        WorkingDirectory = "%t/duckling";
        Restart = "on-failure";
        ProtectSystem = "strict";
        ProtectHome = true;
        PrivateTmp = true;
        PrivateDevices = true;
        NoNewPrivileges = true;
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
        ];
      };
    };
  };
}
