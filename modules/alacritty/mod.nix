{ ... }:
let
  pname = "sm-alacritty";
  shiftEnter = builtins.fromJSON ''"\u001b[13;2u"'';
  ctrlSlash = builtins.fromJSON ''"\u001f"'';
in
{
  modules.shared.alacritty =
    {
      config,
      inputs,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      package = inputs.wrapper-modules.wrappers.alacritty.wrap {
        inherit pkgs;

        aliases = [ pname ];
        wrapperImplementation = "binary";

        settings = {
          # env.TERM = "xterm-256color";

          window.decorations = "Buttonless";
          window.option_as_alt = "Both";

          font = {
            size = 14;
            normal.family = "JetBrainsMono Nerd Font";
          };

          keyboard.bindings = [
            {
              key = "Return";
              mods = "Shift";
              chars = shiftEnter;
            }
            {
              key = "NumpadEnter";
              mods = "Shift";
              chars = shiftEnter;
            }
            {
              key = "Slash";
              mods = "Control";
              chars = ctrlSlash;
            }
          ];

          colors = {
            primary = {
              background = "#282c34";
              foreground = "#abb2bf";
            };

            cursor = {
              cursor = "#ed8796";
              text = "#282c34";
            };
          };
        };
      };
    in
    {
      options.alacritty.enable = lib.mkEnableOption "Alacritty terminal setup";

      config = lib.mkIf config.alacritty.enable (
        if options.system ? primaryUser then
          inputs.wrapper-modules.wrappers.darwinApp.wrap {
            inherit config pkgs;
            cli = "alacritty";
            # Nixpkgs links Contents/MacOS to bin; give the signer a real executable.
            package = (pkgs.callPackage inputs.nix-mac-app-identity { }).stabilizeApp (
              pkgs.runCommand "alacritty-native" { } ''
                mkdir -p "$out"
                cp -RL ${pkgs.alacritty}/Applications "$out/"
              ''
            );
            bundle = "Alacritty";
            launcher = pname;
            files."alacritty/alacritty.toml" =
              package.configuration.constructFiles.generatedConfig;
          }
        else
          { environment.systemPackages = [ package ]; }
      );
    };
}
