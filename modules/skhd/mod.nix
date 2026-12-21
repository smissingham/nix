{ lib, ... }:
{
  modules.darwin.skhd =
    {
      config,
      inputs,
      pkgs,
      ...
    }:
    let
      cli = "skhd";
      configFile = "${cli}/skhdrc";
    in
    {
      options.skhd.enable = lib.mkEnableOption "skhd setup";

      config = lib.mkIf config.skhd.enable (
        inputs.wrapper-modules.wrappers.darwinApp.wrap {
          inherit config pkgs cli;
          package = pkgs.skhd;
          plist.NSAppleEventsUsageDescription = "Select Open Location in Brave Origin using System Events.";
          files.${configFile} = ./skhdrc;
          args = [
            "-c"
            "${config.user.paths.config}/${configFile}"
          ];
          agent.EnvironmentVariables = {
            BROWSER = config.user.apps.browser;
            PATH = "/run/current-system/sw/bin:/bin:/usr/bin:/sbin:/usr/sbin";
            TERMINAL = config.user.apps.terminal;
          };
          reload = [ cli ];
        }
      );
    };
}
