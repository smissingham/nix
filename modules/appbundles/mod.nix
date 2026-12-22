flake@{ ... }:
{
  modules.shared.appbundles =
    module@{
      lib,
      pkgs,
      pkgsunstable,
      ...
    }:
    let
      cfg = module.config.appbundles;
      inherit (lib) mkIf optionals;

      packages = {
        comms = optionals pkgs.stdenv.isLinux [
          pkgsunstable.signal-desktop
        ];

        development = [
          pkgs.sm-cli-devtools
        ]
        ++ optionals (pkgs.stdenv.isLinux) [ pkgs.jetbrains.idea-oss ];

        photography = [
          #pkgs.darktable
          pkgs.exiftool
        ];

        productivity = [
          pkgsunstable.proton-drive-cli
          pkgs.plaud
        ]
        ++ optionals pkgs.stdenv.isLinux [
          pkgsunstable.brave-origin
          pkgs.inkscape
          pkgs.obsidian
          flake.inputs.hex.packages.${pkgs.stdenv.hostPlatform.system}.default
          pkgs.gimp
          pkgs.onlyoffice-desktopeditors
        ];

        entertainment = optionals pkgs.stdenv.isLinux [ pkgsunstable.spotify ];
      };
    in
    {
      imports = [
        flake.config.modules.shared.alacritty
      ];

      options.appbundles = {
        comms.enable = lib.mkEnableOption "communications app bundle";
        development.enable = lib.mkEnableOption "development app bundle";
        productivity.enable = lib.mkEnableOption "productivity app bundle";
        photography.enable = lib.mkEnableOption "photography app bundle";
        entertainment.enable = lib.mkEnableOption "entertainment app bundle";
      };

      config = lib.mkMerge [
        (mkIf cfg.development.enable {
          alacritty.enable = true;
        })
        {
          environment.systemPackages =
            [ ]
            ++ optionals cfg.development.enable packages.development
            ++ optionals cfg.productivity.enable packages.productivity
            ++ optionals cfg.photography.enable packages.photography
            ++ optionals cfg.entertainment.enable packages.entertainment
            ++ optionals cfg.comms.enable packages.comms;
        }
      ];
    };

  modules.darwin.appbundlesHomebrew =
    {
      config,
      inputs,
      lib,
      pkgs,
      pkgsunstable,
      ...
    }:
    let
      cfg = config.appbundles;
      vicinae = inputs.vicinae.packages.${pkgs.stdenv.hostPlatform.system}.default;

      # Expose only the bundles; nixpkgs' CLI wrappers launch the store copies.
      nativeApps = pkgs.linkFarm "native-apps" {
        "Applications/Brave Origin.app" =
          "${pkgsunstable.brave-origin}/Applications/Brave Origin.app";
        "Applications/Obsidian.app" = "${
          pkgsunstable.obsidian.overrideAttrs { dontFixup = true; }
        }/Applications/Obsidian.app";
      };

      # Launch Services only forwards --args to a new process.
      guiCommand =
        command: app:
        pkgs.writeScriptBin command ''
          #!/bin/sh
          if [ "$#" -eq 0 ]; then
            exec /usr/bin/open -a "/Applications/${app}.app"
          fi
          exec /usr/bin/open -na "/Applications/${app}.app" --args "$@"
        '';

      casks = {
        productivity = [
          "inkscape"
          "microsoft-teams"
          "microsoft-excel"
          "microsoft-powerpoint"
          "microsoft-word"
          "onedrive"
          "gimp"
          "hex"
          "loom"
          "plaud"
        ];

        entertainment = [
          "spotify"
          "stremio"
          "vlc"
          "obs"
          "handbrake-app"
          #"kdenlive"
        ];
      };
    in
    {
      imports = [
        flake.config.modules.darwin.aerospace
        flake.config.modules.darwin.skhd
      ];
      options.appbundles.desktop.enable = lib.mkEnableOption "macOS desktop shortcuts, tiling and launcher";
      config.aerospace.enable = lib.mkDefault cfg.desktop.enable;
      config.skhd.enable = lib.mkDefault cfg.desktop.enable;
      config.launchd.user.agents.vicinae = lib.mkIf cfg.desktop.enable {
        serviceConfig = {
          ProgramArguments = [
            "${vicinae}/bin/vicinae"
            "server"
          ];
          RunAtLoad = true;
          KeepAlive.SuccessfulExit = false;
          ProcessType = "Interactive";
        };
      };

      # One-time migration: retire only bundles marked by the old local installer.
      config.system.activationScripts.postActivation.text = lib.mkAfter ''
        for name in Alacritty AeroSpace skhd JankyBorders "Filen Sync"; do
          old="/Applications/$name.app"
          [[ ! -L "$old" && -f "$old/Contents/Resources/nix-source" ]] || continue
          [[ $(cat "$old/Contents/Resources/nix-source") == /nix/store/*:/nix/store/*-install.sh* ]] || continue
          /usr/bin/sudo -H -u ${lib.escapeShellArg config.user.username} -- \
            /bin/mv -n "$old" ${lib.escapeShellArg config.user.paths.home}/.Trash/"$name.app.old-$$"
        done
      '';

      config.homebrew.casks =
        lib.optional cfg.comms.enable "signal"
        ++ lib.optionals cfg.productivity.enable casks.productivity
        ++ lib.optionals cfg.entertainment.enable casks.entertainment;

      # Check upstream signatures before Homebrew removes the previous copies.
      config.system.activationScripts.extraActivation.text =
        lib.mkIf cfg.productivity.enable ''
          for app in ${nativeApps}/Applications/*.app; do
            /usr/bin/codesign --verify --strict "$app" || exit 1
          done
        '';

      config.environment.systemPackages =
        lib.optional cfg.desktop.enable vicinae
        ++ lib.optional cfg.comms.enable (guiCommand "signal-desktop" "Signal")
        ++ lib.optionals cfg.productivity.enable [
          nativeApps
          (guiCommand "brave-origin" "Nix Apps/Brave Origin")
          (guiCommand "obsidian" "Nix Apps/Obsidian")
          (pkgs.writeShellScriptBin "inkscape" ''
            if [ "$#" -eq 0 ]; then
              exec /usr/bin/open -a /Applications/Inkscape.app
            fi
            exec /Applications/Inkscape.app/Contents/MacOS/inkscape "$@"
          '')
        ];
    };
}
