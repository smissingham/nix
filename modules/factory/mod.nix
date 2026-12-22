{ inputs, lib, ... }:
{
  modules.nixos.factoryHost =
    {
      config,
      pkgs,
      pkgsunstable,
      ...
    }:
    let
      stateDir = "/var/lib/factory-v2";
      disk = "${stateDir}/root.raw";
      seed = inputs.factory-seed.packages.${pkgs.stdenv.hostPlatform.system}.disk;
      t3 = toString config.factory.t3HostPort;
      paperclip = toString config.factory.paperclipHostPort;
      workspace = config.factory.workspace;
      socket = "/run/factory-workspace.sock";
      # Publish only after the complete replacement disk is ready.
      prepareDisk = {
        Type = "oneshot";
        UMask = "0077";
        PrivateNetwork = true;
        ProtectHome = true;
        ProtectSystem = "strict";
        ReadWritePaths = [ stateDir ];
        ExecStart = [
          "${pkgs.coreutils}/bin/cp --reflink=auto --sparse=always --remove-destination -T ${seed}/factory.img ${disk}.new"
          "${pkgs.coreutils}/bin/truncate --size=>256G ${disk}.new"
          "${pkgs.coreutils}/bin/chown root:factory-v2 ${disk}.new"
          "${pkgs.coreutils}/bin/chmod 0660 ${disk}.new"
        ];
      };
    in
    {
      options.factory = {
        operator = lib.mkOption {
          type = lib.types.str;
          description = "Local user allowed to connect to the Factory SSH socket.";
        };
        workspace = lib.mkOption {
          type = lib.types.path;
          description = "Dedicated writable Factory working tree, outside the host flake.";
        };
        t3HostPort = lib.mkOption { type = lib.types.port; };
        paperclipHostPort = lib.mkOption { type = lib.types.port; };
        uplinks = lib.mkOption {
          type = lib.types.nonEmptyListOf (lib.types.strMatching "[a-zA-Z0-9_.-]+");
          description = "Physical interfaces allowed for Factory internet traffic.";
        };
      };

      config = {
        assertions = [
          {
            assertion =
              !(config.networking.nftables.enable && config.networking.nftables.flushRuleset);
            message = "Factory requires table-scoped firewall reloads; a global flush removes its egress filter.";
          }
        ];
        users.groups.factory-v2 = { };
        users.users.factory-v2 = {
          isSystemUser = true;
          group = "factory-v2";
        };

        # Only this identity can serve files. QEMU receives a socket, never a home mount.
        users.groups.factory-files.gid = 885;
        users.users.factory-files = {
          uid = 885;
          group = "factory-files";
          isSystemUser = true;
        };
        systemd.sockets.factory-workspace = {
          unitConfig = {
            RequiresMountsFor = workspace;
            ConditionPathIsDirectory = workspace;
            ConditionPathIsSymbolicLink = "!${workspace}";
          };
          socketConfig = {
            ListenStream = socket;
            SocketUser = "factory-v2";
            SocketMode = "0600";
            RemoveOnStop = true;
          };
        };
        systemd.services.factory-workspace.serviceConfig = {
          User = "factory-files";
          ProtectHome = "tmpfs";
          ProtectSystem = "strict";
          PrivateNetwork = true;
          PrivateTmp = true;
          NoNewPrivileges = true;
          BindPaths = [ "${workspace}:/run/factory-export:norbind" ];
          ReadWritePaths = [ "/run/factory-export" ];
          # Squash every guest identity into one unprivileged host account.
          ExecStart =
            [
              "${pkgs.virtiofsd}/bin/virtiofsd --fd=3 --shared-dir=/run/factory-export"
              "--sandbox=namespace --uid-map=:0:885:1: --gid-map=:0:885:1:"
              "--translate-uid=squash-guest:0:0:4294967295 --translate-uid=squash-host:0:1000:4294967295"
              "--translate-gid=squash-guest:0:0:4294967295 --translate-gid=squash-host:0:100:4294967295"
            ]
            |> builtins.concatStringsSep " ";
        };

        systemd.tmpfiles.rules = [ "d ${stateDir} 0750 root factory-v2 -" ];
        environment.systemPackages = [
          pkgs.socat
          pkgs.openssh
          (pkgs.writers.writeNuBin "factory" (builtins.readFile ./factory.nu))
        ];
        # Expose only SSH, never the monitor or the privileged serial console.
        systemd.sockets.factory-ssh = {
          wantedBy = [ "sockets.target" ];
          socketConfig = {
            ListenStream = "/run/factory-ssh.sock";
            SocketUser = config.factory.operator;
            SocketMode = "0600";
            RemoveOnStop = true;
          };
        };
        systemd.services.factory-ssh.serviceConfig = {
          User = "factory-v2";
          RestrictAddressFamilies = "AF_UNIX";
          NoNewPrivileges = true;
          ProtectHome = true;
          ProtectSystem = "strict";
          ExecStart = "${config.systemd.package}/lib/systemd/systemd-socket-proxyd /run/factory/ssh.sock";
        };
        # Normal activation never replaces an existing disk.
        systemd.services.factory-v2-provision = {
          before = [ "factory-v2.service" ];
          unitConfig = {
            RequiresMountsFor = stateDir;
            ConditionPathExists = "!${disk}";
          };
          serviceConfig = prepareDisk // {
            ExecStartPost = "${pkgs.coreutils}/bin/mv --no-clobber -T ${disk}.new ${disk}";
          };
        };
        systemd.services.factory-v2-reset = {
          description = "Replace the stopped Factory VM disk with the installed seed";
          conflicts = [
            "factory-v2.service"
            "factory-v2-provision.service"
          ];
          after = [
            "factory-v2.service"
            "factory-v2-provision.service"
          ];
          unitConfig.RequiresMountsFor = stateDir;
          serviceConfig = prepareDisk // {
            ExecStartPost = "${pkgs.coreutils}/bin/mv -fT ${disk}.new ${disk}";
          };
        };
        systemd.services.factory-v2 = {
          description = "Factory v2 KVM guest";
          wantedBy = [ "multi-user.target" ];
          requires = [ "factory-v2-provision.service" ];
          wants = [ "factory-workspace.socket" ];
          after = [
            "factory-workspace.socket"
            "firewall.service"
            "nftables.service"
          ];
          unitConfig.RequiresMountsFor = disk;
          serviceConfig = {
            Restart = "on-failure";
            RestartSec = "10s";
            User = "factory-v2";
            SupplementaryGroups = [ "kvm" ];
            # QEMU's hostfwd grammar uses '-' as the path separator.
            RuntimeDirectory = "factory";
            RuntimeDirectoryMode = "0700";
            UMask = "0077";

            NoNewPrivileges = true;
            CapabilityBoundingSet = "";
            ProtectSystem = "strict";
            ReadWritePaths = [ disk ];
            ProtectHome = true;
            PrivateTmp = true;
            ProtectKernelTunables = true;
            ProtectKernelModules = true;
            ProtectControlGroups = true;
            RestrictNamespaces = true;
            RestrictSUIDSGID = true;
            DevicePolicy = "closed";
            DeviceAllow = [ "/dev/kvm rw" ];
            RestrictAddressFamilies = "AF_UNIX AF_INET AF_NETLINK";
            # Keep private networks blocked during host firewall maintenance.
            IPAddressDeny = [
              "::/0"
              "10.0.0.0/8"
              "100.64.0.0/10"
              "169.254.0.0/16"
              "172.16.0.0/12"
              "192.168.0.0/16"
            ];

            ExecStartPre = [
              "${pkgs.coreutils}/bin/test -f ${disk}"
              "${pkgs.coreutils}/bin/test -s ${disk}"
              # SLIRP opens host sockets as factory-v2. Replace its OUTPUT filter atomically.
              "+${pkgs.nftables}/bin/nft -f ${pkgs.writeText "factory-v2-egress.nft" ''
                destroy table inet factory_v2
                table inet factory_v2 {
                  chain output {
                    type filter hook output priority 10; policy accept;
                    meta skuid "factory-v2" jump egress
                  }
                  chain egress {
                    oifname "lo" ip daddr 127.0.0.1 tcp sport { ${t3}, ${paperclip} } ct direction reply ct state established accept
                    meta nfproto != ipv4 counter drop
                    oifname != { ${
                      config.factory.uplinks |> lib.concatMapStringsSep ", " builtins.toJSON
                    } } counter drop
                    fib daddr type != unicast counter drop
                    ip daddr { 0.0.0.0/8, 10.0.0.0/8, 100.64.0.0/10, 127.0.0.0/8, 169.254.0.0/16,
                               172.16.0.0/12, 192.0.0.0/24, 192.0.2.0/24, 192.88.99.0/24, 192.168.0.0/16,
                               198.18.0.0/15, 198.51.100.0/24, 203.0.113.0/24, 224.0.0.0/3 } counter drop
                    ip daddr { 1.1.1.1, 9.9.9.9 } meta l4proto { tcp, udp } th dport 53 accept
                    tcp dport { 80, 443 } accept
                    counter drop
                  }
                }
              ''}"
            ];
            ExecStart = pkgs.writers.writeNu "factory-run" /* nu */ ''
              let args = [
                -machine "q35,accel=kvm" -cpu host -smp "24" -m "48G"
                -nodefaults -no-user-config -display none
                -monitor "unix:/run/factory/monitor.sock,server=on,wait=off"
                -drive "file=${disk},format=raw,if=virtio" -boot "order=c,strict=on"
                -serial "unix:/run/factory/console.sock,server=on,wait=off"
                -nic "user,model=virtio-net-pci,mac=02:00:00:00:00:03,ipv6=off,hostfwd=tcp:127.0.0.1:${t3}-:3773,hostfwd=tcp:127.0.0.1:${paperclip}-:3100,hostfwd=unix:/run/factory/ssh.sock-:22"
              ]
              let share = if ("${socket}" | path exists) {
                [
                  -object "memory-backend-memfd,id=ram,size=48G,share=on"
                  -machine "memory-backend=ram"
                  -chardev "socket,id=work,path=${socket}"
                  -device "vhost-user-fs-pci,chardev=work,tag=factory"
                ]
              } else { [] }
              exec ${pkgsunstable.qemu_kvm}/bin/qemu-system-x86_64 ...$args ...$share
            '';
            # Give the guest time to flush its disk before systemd terminates QEMU.
            ExecStop = pkgs.writers.writeNu "factory-poweroff" /* nu */ ''
              "system_powerdown\n" | ^${pkgs.socat}/bin/socat - UNIX-CONNECT:/run/factory/monitor.sock | ignore
              exec ${pkgs.coreutils}/bin/tail $"--pid=($env.MAINPID)" -f /dev/null
            '';
            TimeoutStopSec = "90s";
          };
        };
      };
    };
}
