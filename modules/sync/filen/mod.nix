{ lib, ... }:
{
  modules.shared.filen =
    {
      config,
      options,
      pkgs,
      ...
    }:
    let
      # Nixpkgs still ships the retired TypeScript CLI.
      package = pkgs.stdenvNoCC.mkDerivation (final: {
        pname = "filen-cli";
        version = "0.3.1";
        src =
          let
            release =
              {
                aarch64-darwin = {
                  target = "aarch64-apple-darwin";
                  hash = "sha256-M7Hn73QSSqaYG670lOTP4VMM+d91BafDp5r32l06+Cc=";
                };
                aarch64-linux = {
                  target = "aarch64-unknown-linux-musl";
                  hash = "sha256-pgZOP8D05XuwtDfhJapsCiOqa9/F070ZtWDJcx/19eg=";
                };
                x86_64-linux = {
                  target = "x86_64-unknown-linux-musl";
                  hash = "sha256-Bh9Xx0/GTPgHWknYSxCmYzNp42qCYu7EmtO59CCEu2w=";
                };
              }
              .${pkgs.stdenv.hostPlatform.system};
          in
          pkgs.fetchurl {
            url = "https://github.com/FilenCloudDienste/filen-cli-releases/releases/download/${final.version}/filen-cli-${final.version}-${release.target}";
            inherit (release) hash;
          };
        dontUnpack = true;
        dontFixup = true;
        installPhase = ''install -Dm755 "$src" "$out/bin/filen"'';
        meta.mainProgram = "filen";
      });
      cli = package.meta.mainProgram;
      pairs = config.sync.filen.paths;
      registry = pairs |> builtins.toJSON |> pkgs.writeText "${cli}-pairs.json";

      command = [
        (lib.getExe package)
        "--skip-update"
        "--no-input"
        "--yes"
        "--quiet"
        "sync"
        (toString registry)
      ];
    in
    {
      options.sync.filen.paths = lib.mkOption {
        default = [ ];
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              local = lib.mkOption { type = lib.types.strMatching "(/|~/).+"; };
              remote = lib.mkOption { type = lib.types.nonEmptyStr; };
              ignore = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
              };
              syncMode = lib.mkOption {
                type = lib.types.enum [
                  "localBackup"
                  "cloudBackup"
                  "localToCloud"
                  "cloudToLocal"
                  "twoWay"
                ];
              };
            };
          }
        );
      };

      config = lib.mkIf (pairs != [ ]) (
        (import ../service.nix { inherit config options lib; } { ${cli} = command; })
        // {
          environment.systemPackages = [ package ];
        }
        // lib.optionalAttrs (options ? systemd) {
          # After one-time CLI login, sync at boot without an interactive session.
          users.users.${config.user.username}.linger = true;
        }
      );
    };
}
