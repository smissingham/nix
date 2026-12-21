{ lib, ... }:
{
  modules.darwin.aerospace =
    {
      config,
      inputs,
      pkgsunstable,
      ...
    }:
    let
      inherit (inputs.wrapper-modules.wrappers) darwinApp;
      pkgs = pkgsunstable;
      appName = "AeroSpace";
      cli = "aerospace";
    in
    {
      options.aerospace.enable = lib.mkEnableOption "AeroSpace setup";

      config = lib.mkIf config.aerospace.enable (
        lib.mkMerge [
          (darwinApp.wrap {
            inherit config pkgs cli;
            package = pkgs.aerospace.overrideAttrs { dontFixup = true; };
            bundle = appName;
            binary = appName;
            files."aerospace/aerospace.toml" = ./aerospace.toml;
            agent.KeepAlive = true;
            reload = [
              cli
              "borders"
            ];
          })
          {
            environment.systemPackages = [ pkgs.jankyborders ];
            launchd.user.agents.borders.serviceConfig = {
              RunAtLoad = true;
              ProgramArguments = [
                (lib.getExe pkgs.jankyborders)
                "style=round"
                "hidpi=on"
                "active_color=0xff00FFDE"
                "width=5.0"
              ];
            };
          }
        ]
      );
    };
}
