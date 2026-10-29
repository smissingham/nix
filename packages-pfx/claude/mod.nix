{ inputs, ... }:
let
  pname = "pfx-claude";
in
{
  perSystem =
    { system, ... }:
    let
      pkgs = import inputs.nixpkgs-unstable {
        inherit system;
        config.allowUnfree = true;
      };
    in
    {
      packages."${pname}" = inputs.wrapper-modules.wrappers.claude-code.wrap {
        inherit pkgs;
        binName = pname;
        unsetVar = [ "DEV" ];
        runShell = [
          ''export CLAUDE_CONFIG_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/${pname}"''
          "mkdir -p $CLAUDE_CONFIG_DIR"
        ];
      };
    };
}
