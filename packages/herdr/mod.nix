let
  pname = "sm-herdr";
in
{
  perSystem =
    {
      config,
      pkgs,
      pkgsunstable,
      ...
    }:
    {
      packages.${pname} = pkgs.writeShellApplication {
        name = pname;
        runtimeInputs = [
          pkgsunstable.herdr
          config.packages.sm-zsh
        ];
        text = ''
          export HERDR_CONFIG_PATH=${./config.toml}
          exec herdr "$@"
        '';
        meta.description = "Sean's wrapped Herdr agent multiplexer";
      };
    };
}
