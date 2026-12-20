/*
  Coeus — `factory nuke --confirm` erases the guest disk, not the host shares.
    factory start          # Start and finish any missing logins
    factory online         # Recheck T3, Codex, Claude, PDT and the ChatGPT tunnel
    factory online --pair  # New browser or expired link
    factory ssh

  Factory — from a project directory:
    factory apply          # Rebuild guest apps and reload their settings
    t3 project add .
    nix develop  # For projects with a Nix dev shell.
*/
flake@{ ... }:
let
  hostName = "factory";
  vcpu = 24;
  memoryGiB = 48;
  diskGiB = 256; # Initial size only; existing disks aren't resized.
  diskImage = "disk/root.img";

  t3Port = 3773;
  akunaPort = "9876";
  sshPort = 2222;
  mac = "02:00:00:00:00:02";
  dns = [
    "1.1.1.1"
    "9.9.9.9"
  ];
in
{
  # Coeus — VM storage and lifecycle
  modules.nixos.factoryHost =
    { config, pkgs, ... }:
    let
      unit = "microvm@${hostName}.service";
      diskDir = "${config.user.paths.data}/microvms/${hostName}";
      stateDir = "${config.microvm.stateDir}/${hostName}";
      diskBind = "${diskDir}:${stateDir}/disk";
      ssh = builtins.concatStringsSep " " [
        "${pkgs.openssh}/bin/ssh -F /dev/null -p ${toString sshPort} -l ${config.user.username}"
        "-o HostKeyAlias=factory -o StrictHostKeyChecking=yes -o BatchMode=yes"
        "-o UserKnownHostsFile=~/.ssh/factory_known_hosts -o GlobalKnownHostsFile=/dev/null"
        "-o ForwardAgent=no -o ForwardX11=no -o IdentitiesOnly=yes -o EscapeChar=none"
        "-o LogLevel=ERROR -o ConnectTimeout=3"
      ];
    in
    {
      imports = [ flake.inputs.microvm-nix.nixosModules.host ];
      microvm.vms.${hostName}.evaluatedConfig =
        flake.inputs.self.nixosConfigurations.${hostName};

      # Give only these units access through the private home directory.
      systemd.tmpfiles.rules = [ "d ${diskDir} 0700 microvm kvm -" ];
      systemd.services."microvm@${hostName}" = {
        unitConfig.RequiresMountsFor = diskDir;
        serviceConfig = {
          BindPaths = [ diskBind ];
          ProtectHome = "tmpfs";
          PrivateTmp = true;
          NoNewPrivileges = true;
          RestrictAddressFamilies = "AF_UNIX AF_INET AF_NETLINK";
          # Keep private networks blocked even during host firewall maintenance.
          IPAddressDeny = [
            "::/0"
            "10.0.0.0/8"
            "100.64.0.0/10"
            "169.254.0.0/16"
            "172.16.0.0/12"
            "192.168.0.0/16"
          ];
          # SLIRP opens host sockets as microvm. Filter OUTPUT, not FORWARD.
          # Replace atomically before every start; failure prevents QEMU starting.
          ExecStartPre = "+${pkgs.nftables}/bin/nft -f ${pkgs.writeText "factory-egress.nft" ''
            destroy table inet factory
            table inet factory {
              chain output {
                type filter hook output priority 10; policy accept;
                meta skuid "microvm" jump egress
              }
              chain egress {
                oifname "lo" ip daddr 127.0.0.1 tcp sport { ${toString sshPort}, ${toString t3Port} } ct direction reply ct state established accept
                meta nfproto != ipv4 counter drop
                oifname != { "wlp7s0", "enp6s0" } counter drop
                fib daddr type != unicast counter drop
                ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16,
                           172.16.0.0/12, 192.0.0.0/24, 192.0.2.0/24, 192.88.99.0/24, 192.168.0.0/16,
                           198.18.0.0/15, 198.51.100.0/24, 203.0.113.0/24, 224.0.0.0/3 } counter drop
                ip daddr { ${builtins.concatStringsSep ", " dns} } meta l4proto { tcp, udp } th dport 53 accept
                tcp dport { 80, 443 } accept
                counter drop
              }
            }
          ''}";
        };
      };

      # QEMU user networking can't reach services bound to guest loopback.
      systemd.services."${hostName}-akuna" = {
        description = "Forward local Akuna requests to ${hostName} over SSH";
        wantedBy = [ unit ];
        bindsTo = [ unit ];
        after = [ unit ];
        serviceConfig = {
          User = config.user.username;
          ExecStart = builtins.concatStringsSep " " [
            "${ssh} -o ExitOnForwardFailure=yes -N"
            "-L 127.0.0.1:${akunaPort}:127.0.0.1:${akunaPort}"
            "-L [::1]:${akunaPort}:127.0.0.1:${akunaPort}"
            "127.0.0.1"
          ];
          Restart = "always";
          RestartSec = "5s";
        };
      };

      systemd.services."${hostName}-nuke" = {
        description = "Stop ${hostName} and remove its persistent disk";
        conflicts = [ unit ];
        after = [ unit ];
        serviceConfig = {
          Type = "oneshot";
          User = "microvm";
          WorkingDirectory = stateDir;
          BindPaths = [ diskBind ];
          ExecStart = "${pkgs.coreutils}/bin/rm -f -- ${diskImage}";
        };
      };

      # Allow only the commands used by `factory` to change service state.
      security.polkit = {
        enable = true;
        extraConfig = ''
          polkit.addRule(function(action, subject) {
            if (action.id !== "org.freedesktop.systemd1.manage-units" ||
                subject.user !== "${config.user.username}") return;

            var unit = action.lookup("unit");
            var verb = action.lookup("verb");
            if (unit === "${unit}" && ["start", "stop", "restart"].indexOf(verb) !== -1) {
              return polkit.Result.YES;
            }
          });
        '';
      };

      environment.systemPackages = [
        (pkgs.writeShellApplication {
          name = hostName;
          runtimeInputs = [
            config.systemd.package
            pkgs.coreutils
          ];
          text = ''
            guest=(${ssh})
            tty=-T
            if [[ -t 0 && -t 1 ]]; then tty=-t; fi
            case "''${1:-}" in
              start|restart)
                systemctl "$1" ${unit}
                if [[ ! -s ~/.ssh/factory_known_hosts ]]; then
                  echo "Verify the Factory SSH fingerprint in factory logs, then run factory trust." >&2
                  exit 1
                fi
                # ConnectTimeout only covers the handshake, not a stalled login.
                echo "Waiting for Factory SSH..." >&2
                deadline=$((SECONDS + 60))
                until timeout 6s "''${guest[@]}" 127.0.0.1 true >/dev/null 2>&1; do
                  if (( SECONDS >= deadline )); then
                    echo "SSH unavailable. Check ${hostName} logs, then retry ${hostName} online." >&2
                    exit 1
                  fi
                  sleep 1
                done
                ;;
              online)
                if [[ $# == 2 && $2 == --pair ]]; then
                  exec "''${guest[@]}" "$tty" 127.0.0.1 factory online --pair
                fi
                [[ $# == 1 ]] || { echo "Usage: ${hostName} online [--pair]" >&2; exit 2; }
                ;;
              trust)
                [[ $# == 1 && -t 0 ]] || exit 2
                echo "Compare the fingerprint with factory logs before accepting." >&2
                exec ${pkgs.openssh}/bin/ssh -F /dev/null -p ${toString sshPort} -l ${config.user.username} \
                  -o HostKeyAlias=factory -o UserKnownHostsFile=~/.ssh/factory_known_hosts \
                  -o GlobalKnownHostsFile=/dev/null -o StrictHostKeyChecking=ask \
                  -o HostKeyAlgorithms=ssh-ed25519 -o ForwardAgent=no -o IdentitiesOnly=yes 127.0.0.1 true
                ;;
              stop|status) exec systemctl "$1" ${unit} ;;
              nuke)
                [[ $# == 2 && $2 == --confirm ]] || { echo "Usage: ${hostName} nuke --confirm (erases guest disk)" >&2; exit 2; }
                systemctl start ${hostName}-nuke.service
                rm -f "$HOME/.ssh/factory_known_hosts"
                exit 0
                ;;
              logs) exec journalctl -fu ${unit} ;;
              ssh) exec "''${guest[@]}" 127.0.0.1 ;;
              *) echo "Usage: ${hostName} {start|stop|restart|online|trust|nuke|status|logs|ssh}" >&2; exit 2 ;;
            esac
            exec "''${guest[@]}" "$tty" 127.0.0.1 factory online
          '';
        })
      ];
    };

  # Factory — guest hardware and access
  hosts.${hostName} = {
    system = "x86_64-linux";
    module =
      {
        config,
        inputs,
        lib,
        nixExperimentalFeatures,
        pkgs,
        ...
      }:
      {
        imports = [
          inputs.microvm-nix.nixosModules.microvm
          flake.config.profiles.smissingham
        ];

        networking = {
          inherit hostName;
          enableIPv6 = false;
          firewall.allowedTCPPorts = [ t3Port ];
        };
        systemd.network.networks."10-factory" = {
          matchConfig.MACAddress = mac;
          networkConfig = {
            DHCP = "ipv4";
            DNS = dns;
          };
          dhcpV4Config.UseDNS = false;
        };
        nix.settings.experimental-features = nixExperimentalFeatures;

        microvm = {
          hypervisor = "qemu";
          preStart = "umask 077";
          inherit vcpu;
          mem = memoryGiB * 1024;
          balloon = true;

          # Guest root and Nix store are disks, never exports of host directories.
          volumes = [
            {
              image = diskImage;
              mountPoint = "/";
              size = diskGiB * 1024;
            }
          ];
          writableStoreOverlay = "/nix/.rw-store";
          storeOnDisk = true;
          shares =
            {
              projects = "${config.user.paths.home}/Projects";
              notes = "${config.user.paths.home}/Documents/Notes";
            }
            |> lib.mapAttrsToList (
              tag: path: {
                inherit tag;
                proto = "virtiofs";
                source = path;
                mountPoint = path;
              }
            );
          interfaces = [
            {
              type = "user";
              id = "usernet";
              inherit mac;
            }
          ];
          forwardPorts = [
            {
              host.address = "127.0.0.1";
              host.port = sshPort;
              guest.port = 22;
            }
            {
              host.address = "127.0.0.1";
              host.port = t3Port;
              guest.port = t3Port;
            }
          ];
        };
        services.openssh = {
          enable = true;
          openFirewall = true;
          settings = {
            PermitRootLogin = "no";
            PasswordAuthentication = false;
            KbdInteractiveAuthentication = false;
            AllowAgentForwarding = false;
            X11Forwarding = false;
            AllowTcpForwarding = "local";
            PermitOpen = "127.0.0.1:${akunaPort}";
          };
        };
        systemd.services.factory-fingerprint = {
          wantedBy = [ "multi-user.target" ];
          after = [ "sshd.service" ];
          serviceConfig = {
            Type = "oneshot";
            StandardOutput = "journal+console";
            ExecStart = "${pkgs.openssh}/bin/ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub";
          };
        };

        programs.zsh.enable = true;
        environment.enableAllTerminfo = true;
        users.users.${config.user.username} = {
          isNormalUser = true;
          linger = true; # Run the tunnel without an SSH session.
          uid = 1000;
          openssh.authorizedKeys.keys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAII8CYXGvex6thNNpWp0vbK0xPAFutkXOkuxumtxBEDRR"
          ];
        };

        programs.nix-ld.enable = true;
        fonts.packages = [ pkgs.dejavu_fonts ];
        environment.etc."t3code/policy.json".source =
          "${config.user.paths.home}/Projects/factory/apps/t3code/policy.json";
        environment.profiles = lib.mkBefore [ "$HOME/.local/share/factory-runtime" ];

        # Start the user manager only after the live shares are mounted.
        systemd.services."user@1000" = {
          overrideStrategy = "asDropin";
          unitConfig.RequiresMountsFor = map (
            share: share.mountPoint
          ) config.microvm.shares;
        };
        systemd.user.services.factory-config = {
          wantedBy = [ "default.target" ];
          path = with pkgs; [
            bash
            coreutils
            diffutils
            config.nix.package
            systemd
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = "20min";
            ExecStart = "${pkgs.bash}/bin/bash %h/Projects/factory/scripts/apply.sh --boot";
          };
        };
        systemd.user.paths.factory-roles = {
          wantedBy = [ "default.target" ];
          pathConfig.PathChanged = "%h/Projects/factory/agents/roles";
        };
        systemd.user.services.factory-roles = {
          path = [
            pkgs.coreutils
            pkgs.jq
            pkgs.gnugrep
          ];
          serviceConfig = {
            Type = "oneshot";
            ExecStart = "${pkgs.bash}/bin/bash %h/Projects/factory/scripts/roles.sh";
          };
        };

        environment.systemPackages = [
          pkgs.sm-cli-devtools
          pkgs.git
          pkgs.gnutar
          (pkgs.writeShellApplication {
            name = "factory";
            runtimeInputs = [ pkgs.systemd ];
            text = ''
              case "''${1:-}" in
                apply) exec ${pkgs.bash}/bin/bash "$HOME/Projects/factory/scripts/apply.sh" ;;
                online)
                  shift
                  if [[ ! -f "$HOME/Projects/factory/scripts/apply.sh" ]]; then
                    echo "Check the Projects mount and ~/Projects/factory/scripts/apply.sh on Coeus." >&2
                    exit 1
                  fi
                  systemctl --user start factory-config.service
                  exec "$HOME/.local/share/factory-runtime/bin/online" "$@"
                  ;;
                *) echo "Usage: factory {apply|online [--pair]}" >&2; exit 2 ;;
              esac
            '';
          })
        ];
      };
  };
}
