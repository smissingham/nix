flake@{ ... }:
{
  hosts.plutus = {
    system = "aarch64-darwin";
    module =
      {
        config,
        lib,
        ...
      }:
      {
        imports = [
          flake.config.profiles.smissingham
          flake.config.hosts.shared
          flake.config.modules.shared.appbundles
          flake.config.modules.darwin.appbundlesHomebrew
          flake.config.modules.shared.nixbuilders
          flake.config.modules.shared.sync
          flake.config.modules.darwin.firewall
          flake.config.modules.darwin.homebrew
          flake.config.modules.darwin.podman
          flake.config.modules.darwin.ssh
          flake.config.modules.darwin.tailscale
        ];

        #---------- BUNDLES ----------#
        appbundles = {
          comms.enable = true;
          desktop.enable = true;
          development.enable = true;
          entertainment.enable = true;
          photography.enable = true;
          productivity.enable = true;
        };

        #---------- APPLICATIONS ----------#
        ssh.enable = true;
        tailscale.enable = true;
        podman.enable = true;
        sync = {
          obsidian.paths = [
            {
              local = "${config.user.paths.home}/Documents/Vault";
              remote = "Vault";
              syncMode = "bidirectional";
            }
          ];
          filen.paths = [
            {
              local = "~/Documents/Nix";
              remote = "/Nix";
              syncMode = "twoWay";
            }
            {
              local = "~/Documents/Projects";
              remote = "/backups/plutus/projects";
              syncMode = "localBackup";
            }
            {
              local = "~/Documents/Vault";
              remote = "/backups/plutus/vault";
              syncMode = "localBackup";
            }
            {
              local = "~/.ssh";
              remote = "/backups/plutus/ssh";
              syncMode = "localBackup";
            }
          ];
        };

        #---------- FEATURES ----------#
        homebrewSetup.enable = true;
        nixbuilders = {
          enable = true;
          systems = [
            "aarch64-linux"
            "aarch64-darwin"
            "x86_64-darwin"
          ];
        };

        #---------- HOST IDENTITY ----------#
        networking = {
          hostName = "plutus";
          computerName = "plutus";
        };

        #---------- SYSTEM BEHAVIOR ----------#
        system = {
          # power.sleep.display applies one timeout to both power sources.
          activationScripts.extraActivation.text = lib.mkAfter ''
            /usr/bin/pmset -c displaysleep 5
            /usr/bin/pmset -b displaysleep 2

            # macOS requires authentication to change the effective lock delay.
            lockIsImmediate() {
              sudo --user=${config.user.username} -- /usr/sbin/sysadminctl -screenLock status 2>&1 |
                grep -Fq 'screenLock delay is immediate'
            }
            if ! lockIsImmediate; then
              sudo --user=${config.user.username} -- /usr/sbin/sysadminctl -screenLock immediate -password -
              lockIsImmediate || { echo "Could not verify immediate screen lock" >&2; exit 1; }
            fi
          '';

          defaults = {
            ".GlobalPreferences"."com.apple.mouse.scaling" = 2.5;

            dock = {
              autohide = true;
              show-recents = false;
              orientation = "right";
              magnification = true;
              largesize = 64;
              tilesize = 48;
              expose-group-apps = true;
              mru-spaces = false;
            };

            finder = {
              _FXShowPosixPathInTitle = true;
              FXEnableExtensionChangeWarning = false;
              FXPreferredViewStyle = "Nlsv";
              FXDefaultSearchScope = "SCcf";
              _FXSortFoldersFirst = true;
              AppleShowAllFiles = true;
              QuitMenuItem = true;
              ShowStatusBar = true;
              ShowPathbar = true;
            };

            NSGlobalDomain = {
              AppleShowAllExtensions = true;
              AppleInterfaceStyle = "Dark";
              InitialKeyRepeat = 15;
              KeyRepeat = 2;
              NSAutomaticCapitalizationEnabled = false;
              NSAutomaticDashSubstitutionEnabled = false;
              NSAutomaticPeriodSubstitutionEnabled = false;
              NSAutomaticQuoteSubstitutionEnabled = false;
              NSNavPanelExpandedStateForSaveMode = true;
              NSNavPanelExpandedStateForSaveMode2 = true;
            };

            SoftwareUpdate.AutomaticallyInstallMacOSUpdates = true;
            CustomSystemPreferences."/Library/Preferences/com.apple.SoftwareUpdate" = {
              AutomaticCheckEnabled = true;
              AutomaticDownload = true;
              ConfigDataInstall = true;
              CriticalUpdateInstall = true;
            };

            CustomUserPreferences = {
              "com.apple.desktopservices" = {
                DSDontWriteNetworkStores = true;
                DSDontWriteUSBStores = true;
              };

              "com.apple.finder" = {
                SidebarZoneOrder1 = [
                  "favorites"
                  "devices"
                  "locations"
                  "tags"
                  "icloud_drive"
                ];
              };
            };
          };
        };
      };
  };
}
