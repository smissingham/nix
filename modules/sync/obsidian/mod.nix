{ lib, ... }:
{
  modules.shared.obsidian =
    {
      config,
      options,
      pkgsunstable,
      ...
    }:
    let
      cli = "obsidian";
      ob = "${pkgsunstable.obsidian-headless}/bin/ob";
      pairs = config.sync.obsidian.paths;
      service = import ../_service.nix { inherit config options lib; };
      command =
        action: vaults:
        pkgsunstable.writers.writeNuBin "${cli}-${action}" /* nu */ ''
          let pairs = open ${pkgsunstable.writeText "${cli}-pairs.json" (builtins.toJSON vaults)}
          for pair in $pairs {
            let vault = $pair.local
            if ($vault | path type) != "dir" {
              error make {msg: $"Missing vault: ($vault)"}
            }
            # A headless-only vault has no Desktop plugin settings.
            let plugins = $vault | path join .obsidian core-plugins.json
            if ($plugins | path type) != null and (open --raw $plugins | from json --strict | get sync) != false {
              error make {msg: $"Disable Desktop Sync in ($vault) before using Headless Sync."}
            }
          }
          for pair in $pairs {
            if "${action}" == "pair" {
              ^${ob} sync-setup --path $pair.local --vault $pair.remote
            }
            let status = ^${ob} sync-status --path $pair.local --json
            if ($status | from json --strict | get vaultName) != $pair.remote {
              error make {msg: $"Check Obsidian pairing for ($pair.local) before syncing."}
            }
            let excluded = $pair.ignore | str join ","
            ^${ob} sync-config --path $pair.local --mode $pair.syncMode --file-types "image,audio,pdf,video,unsupported" --excluded-folders $excluded --configs ""
            if "${action}" == "sync" {
              ^${ob} sync --path $pair.local
            } else if "${action}" == "continuous" {
              exec ${ob} sync --path $pair.local --continuous
            }
          }
        '';
    in
    {
      options.sync.obsidian.paths = lib.mkOption {
        default = [ ];
        type = lib.types.listOf (
          lib.types.submodule {
            options = {
              local = lib.mkOption { type = lib.types.strMatching "/.+"; };
              remote = lib.mkOption { type = lib.types.nonEmptyStr; };
              syncMode = lib.mkOption {
                type = lib.types.enum [
                  "bidirectional"
                  "pull-only"
                  "mirror-remote"
                ];
              };
              ignore = lib.mkOption {
                type = lib.types.listOf (lib.types.strMatching "[^,]+");
                default = [ ];
              };
            };
          }
        );
      };

      config = lib.mkIf (pairs != [ ]) (
        (
          pairs
          |> map (
            pair:
            let
              name = builtins.hashString "sha256" pair.local |> builtins.substring 0 12;
            in
            lib.nameValuePair "obsidian-${name}" [
              "${command "continuous" [ pair ]}/bin/obsidian-continuous"
            ]
          )
          |> builtins.listToAttrs
          |> service
        )
        // {
          environment.systemPackages = [
            pkgsunstable.obsidian-headless
            (command "pair" pairs)
            (command "sync" pairs)
          ];
        }
      );
    };
}
