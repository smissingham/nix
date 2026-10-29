{ inputs, ... }:
let
  pname = "sm-opencode";
in
{
  perSystem =
    { pkgs, ... }:
    {
      packages.sm-opencode = inputs.wrapper-modules.wrappers.sops.wrap {
        inherit pkgs;
        binName = pname;
        aliases = [ "opencode" ];
        age.yubikey = true;
        secrets.file = ../../secrets/llm-personal.env;
        secrets.env.export.keys = [
          "Z_AI_API_KEY"
          "JINA_API_KEY"
          "HF_IE_URL"
          "HF_IE_INFERENCE"
        ];
        settings.creation_rules = [
          {
            path_regex = ".*";
            key_groups = [
              {
                age = [
                  "age1yubikey1qtpugaket6nqs3ezudp7w5n0h8xdwhdawsf6rus4ctfm249g5kg7vxm7egz"
                  "age1yubikey1q08jxsggfcsrvcjaq8kvnl4mxwnlnqx3wwxwlcwx30x6rxleh20rzdv0pep"
                ];
              }
            ];
          }
        ];
        package = inputs.wrapper-modules.lib.wrapPackage {
          inherit pkgs;
          package =
            inputs.nixpkgs-unstable.legacyPackages.${pkgs.stdenv.hostPlatform.system}.opencode;
          aliases = [ pname ];
          runShell = [
            ''export OPENCODE_CONFIG_DIR="''${XDG_CONFIG_HOME:-$HOME/.config}/opencode"''
          ];
        };
      };
    };
}
