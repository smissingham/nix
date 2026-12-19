{ inputs, ... }:
{
  perSystem =
    { pkgs, pkgsunstable, ... }:
    {
      packages.sm-pi = inputs.wrapper-modules.lib.wrapPackage {
        inherit pkgs;
        package = pkgsunstable.pi-coding-agent;
        binName = "sm-pi";
        aliases = [ "pi" ];
        runShell = [
          ''export PI_CODING_AGENT_DIR="''${PI_CODING_AGENT_DIR:-''${XDG_CONFIG_HOME:-$HOME/.config}/pi}"''
        ];
      };
    };
}
