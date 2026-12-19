{ inputs, ... }:
let
  pname = "pfx-claude";
in
{
  perSystem =
    { pkgsunstable, ... }:
    {
      packages."${pname}" = inputs.wrapper-modules.wrappers.claude-code.wrap {
        pkgs = pkgsunstable;
        binName = pname;
        unsetVar = [ "DEV" ];
        runShell = [
          ''export CLAUDE_CONFIG_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/${pname}"''
          "mkdir -p $CLAUDE_CONFIG_DIR"
        ];
      };
    };
}
