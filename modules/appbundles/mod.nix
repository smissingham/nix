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
        comms = [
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
          #pkgsunstable.filen-desktop
          pkgsunstable.proton-drive-cli
          pkgsunstable.brave-origin
          pkgsunstable.chatgpt
          pkgs.plaud
          pkgs.inkscape
          pkgs.obsidian
        ]
        ++ optionals (pkgs.stdenv.isLinux && pkgsunstable ? handy) [
          pkgsunstable.handy
        ]
        ++ optionals (pkgs.stdenv.isLinux) [
          pkgs.gimp
          pkgs.onlyoffice-desktopeditors
        ];

        entertainment = [ pkgsunstable.spotify ];
      };
    in
    {
      imports = [
        flake.config.modules.shared.alacritty
        flake.config.modules.shared.spacedrive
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
        (mkIf cfg.productivity.enable {
          spacedrive.enable = true;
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
    { config, lib, ... }:
    let
      cfg = config.appbundles;

      casks = {
        productivity = [
          "proton-drive"
          "raycast"
          "microsoft-teams"
          "microsoft-excel"
          "microsoft-powerpoint"
          "microsoft-word"
          "onedrive"
          "gimp"
          "loom"
          "claude"
          "plaud"
        ];

        entertainment = [
          "stremio"
          "vlc"
          "obs"
          "handbrake-app"
          #"kdenlive"
        ];
      };
    in
    {
      config.homebrew.casks =
        lib.optionals cfg.productivity.enable casks.productivity
        ++ lib.optionals cfg.entertainment.enable casks.entertainment;
    };
}
