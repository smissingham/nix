{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-25.11";
    cua.url = "github:trycua/cua/cua-driver-rs-v0.84.0";
    tools.url = "github:smissingham/nix";
  };

  outputs =
    inputs@{ nixpkgs, self, ... }:
    {
      nixosConfigurations.factory = nixpkgs.lib.nixosSystem {
        system = "x86_64-linux";
        specialArgs = {
          inherit inputs;
          username = "smissingham";
        };
        modules = [ ./configuration.nix ];
      };

      packages.x86_64-linux.disk = import "${nixpkgs}/nixos/lib/make-disk-image.nix" {
        inherit (self.nixosConfigurations.factory) config pkgs;
        inherit (nixpkgs) lib;
        baseName = "factory";
        format = "raw";
        partitionTableType = "legacy";
        copyChannel = false;
        # Give the guest its own editable flake, not the enclosing host repo.
        contents =
          map
            (name: {
              source = ./. + "/${name}";
              target = "/etc/nixos/${name}";
              mode = "0644";
            })
            [
              "flake.nix"
              "flake.lock"
              "configuration.nix"
              "cua.nix"
            ];
      };
    };
}
