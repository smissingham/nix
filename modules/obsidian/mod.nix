{ lib, ... }:
{
  modules.darwin.obsidian =
    {
      config,
      pkgs,
      pkgsunstable,
      ...
    }:
    let
      cfg = config.obsidian;
      root = "${config.user.paths.home}/Documents/Notes";
      ob = "${pkgsunstable.obsidian-headless}/bin/ob";
      checkDesktop = name: ''
        if ! ${pkgs.jq}/bin/jq -e '.sync == false' ${lib.escapeShellArg "${root}/${name}/.obsidian/core-plugins.json"} >/dev/null; then
          echo ${lib.escapeShellArg "Disable Desktop Sync in ${name} before using Headless Sync."} >&2
          exit 1
        fi
      '';
    in
    {
      options.obsidian = {
        vaults = lib.mkOption {
          type = lib.types.attrsOf lib.types.nonEmptyStr;
          default = { };
          description = "Local folder names under ~/Documents/Notes mapped to existing remote vaults.";
        };
        continuous = lib.mkEnableOption "continuous Headless Sync after pairing";
      };

      config = lib.mkIf (cfg.vaults != { }) {
        environment.systemPackages = [
          pkgsunstable.obsidian-headless
          (pkgs.writeShellScriptBin "obsidian-pair" ''
            set -eu
            ${lib.concatMapStrings checkDesktop (builtins.attrNames cfg.vaults)}
            ${lib.concatStrings (
              lib.mapAttrsToList (name: remote: ''
                ${ob} sync-setup --path ${lib.escapeShellArg "${root}/${name}"} --vault ${lib.escapeShellArg remote}
              '') cfg.vaults
            )}
          '')
        ];

        launchd.user.agents = lib.mkIf cfg.continuous (
          cfg.vaults
          |> lib.mapAttrs' (
            name: _:
            lib.nameValuePair "obsidian-${name}" {
              serviceConfig = {
                ProgramArguments = [
                  (toString (
                    pkgs.writeShellScript "obsidian-${name}" ''
                      ${checkDesktop name}
                      exec ${ob} sync --path ${lib.escapeShellArg "${root}/${name}"} --continuous
                    ''
                  ))
                ];
                RunAtLoad = true;
                KeepAlive = true;
                ThrottleInterval = 60;
                Umask = 63;
                StandardErrorPath = "${config.user.paths.home}/Library/Logs/org.nixos.obsidian-${name}.log";
              };
            }
          )
        );
      };
    };
}
