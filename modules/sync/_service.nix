{
  config,
  options,
  lib,
}:
commands:
if options ? launchd then
  {
    launchd.user.agents = lib.mapAttrs (name: command: {
      serviceConfig = {
        ProgramArguments = command;
        RunAtLoad = true;
        KeepAlive = true;
        ThrottleInterval = 60;
        Umask = 63; # 0077 in decimal
        StandardErrorPath = "${config.user.paths.home}/Library/Logs/org.nixos.${name}.log";
      };
    }) commands;
  }
else
  {
    systemd.user.services = lib.mapAttrs (name: command: {
      description = "Continuous sync: ${name}";
      wantedBy = [ "default.target" ];
      unitConfig.ConditionUser = config.user.username;
      serviceConfig = {
        ExecStart = lib.escapeShellArgs command;
        Restart = "always";
        RestartSec = 60;
        UMask = "0077";
      };
    }) commands;
  }
