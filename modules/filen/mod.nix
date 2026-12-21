{ lib, ... }:
{
  modules.shared.filen =
    {
      config,
      options,
      pkgs,
      pkgsunstable,
      ...
    }:
    let
      cfg = config.filen;
      syncPairs =
        cfg.syncPairs |> lib.mapAttrsToList (alias: pair: pair // { inherit alias; });
      command = [
        "${pkgsunstable.filen-cli}/bin/filen"
        "sync"
        (toString (pkgs.writeText "syncPairs.json" (builtins.toJSON syncPairs)))
        "--continuous"
        "--quiet"
        "--skip-update"
      ];
    in
    {
      options.filen.enable = lib.mkEnableOption "continuous Filen sync";
      options.filen.syncPairs = lib.mkOption {
        default = { };
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              local = lib.mkOption { type = lib.types.str; };
              remote = lib.mkOption { type = lib.types.str; };
              syncMode = lib.mkOption {
                type = lib.types.enum [
                  "localBackup"
                  "cloudBackup"
                  "localToCloud"
                  "cloudToLocal"
                  "twoWay"
                ];
              };
              ignore = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
              };
            };
          }
        );
      };

      config = lib.mkIf cfg.enable (
        {
          environment.systemPackages = [ pkgsunstable.filen-cli ];
          assertions = [
            {
              assertion = cfg.syncPairs != { };
              message = "filen.enable requires at least one filen.syncPairs entry.";
            }
          ];
        }

        # ---------- Darwin ---------- #
        // lib.optionalAttrs (options ? launchd) {
          launchd.user.agents.filen.serviceConfig = {
            ProgramArguments = command;
            RunAtLoad = true;
            KeepAlive = true;
            ThrottleInterval = 60;
            Umask = 63; # 0077 in decimal
            StandardOutPath = "${config.user.paths.home}/Library/Logs/org.nixos.filen.log";
            StandardErrorPath = "${config.user.paths.home}/Library/Logs/org.nixos.filen.log";
          };
        }

        # ---------- NixOS ---------- #
        // lib.optionalAttrs (options ? systemd) {
          systemd.user.services.filen = {
            description = "Filen continuous sync";
            wantedBy = [ "default.target" ];
            unitConfig.ConditionUser = config.user.username;
            serviceConfig = {
              ExecStart = lib.escapeShellArgs command;
              Restart = "on-failure";
              RestartSec = 60;
              UMask = "0077";
            };
          };
        }
      );
    };
}
