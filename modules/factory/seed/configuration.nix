{
  inputs,
  lib,
  pkgs,
  username,
  ...
}:
let
  tools = inputs.tools.packages.${pkgs.stdenv.hostPlatform.system};
  projects = "/home/${username}/Projects";
  workspace = "${projects}/factory";
in
{
  imports = [ ./cua.nix ];

  boot = {
    initrd.availableKernelModules = [
      "virtio_pci"
      "virtio_blk"
    ];
    kernelParams = [ "console=ttyS0,115200n8" ];
    loader.grub = {
      enable = true;
      device = "/dev/vda";
      configurationLimit = 10;
      extraConfig = ''
        serial --unit=0 --speed=115200
        terminal_input serial
        terminal_output serial
      '';
    };
    growPartition = true;
  };
  fileSystems."/" = {
    device = "/dev/vda1";
    fsType = "ext4";
    autoResize = true;
  };

  # Keep the console and CUA independent of the optional workspace.
  systemd.tmpfiles.rules = [
    "d ${projects} 0750 ${username} users -"
  ];
  fileSystems.${workspace} = {
    device = "factory";
    fsType = "virtiofs";
    options = [
      "nofail"
      "nodev"
      "nosuid"
      "x-systemd.after=systemd-tmpfiles-setup.service"
    ];
  };

  networking = {
    hostName = "factory";
    enableIPv6 = false;
    firewall.allowedTCPPorts = [
      3773
      3100
    ];
    nameservers = [
      "1.1.1.1"
      "9.9.9.9"
    ];
    dhcpcd.extraConfig = "nohook resolv.conf";
  };

  # QEMU forwards the guest port only through a private Unix socket on Coeus.
  services.openssh = {
    enable = true;
    settings = {
      AllowUsers = [ username ];
      PermitRootLogin = "no";
      PasswordAuthentication = true;
      KbdInteractiveAuthentication = false;
      DisableForwarding = true;
      AcceptEnv = "COLORTERM";
    };
  };
  environment.enableAllTerminfo = true;

  users.users = {
    root.hashedPassword = "!";
    ${username} = {
      isNormalUser = true;
      uid = 1000;
      extraGroups = [ "wheel" ];
      initialHashedPassword = "!";
      linger = true;
      shell = tools.sm-zsh;
    };
  };
  security.pam.services.su.requireWheel = true;
  security.sudo.extraConfig = "Defaults:${username} timestamp_timeout=0";

  # Only the serial console can set the initial password.
  systemd.services."serial-getty@" = {
    environment.FACTORY_TTY = "%I";
    serviceConfig.TimeoutStartSec = "infinity";
    serviceConfig.ExecStartPre = pkgs.writers.writeNu "factory-first-boot" /* nu */ ''
      let marker = "/var/lib/factory-passwords-initialized"
      if $env.FACTORY_TTY != "ttyS0" or ($marker | path exists) { exit 0 }
      if (^/run/wrappers/bin/passwd -S ${username} | str starts-with "${username} L ") {
        input "Factory first boot: press Enter to set the password for ${username}." | ignore
        ^/run/wrappers/bin/passwd ${username}
      }
      touch $marker
    '';
  };

  nix.settings.experimental-features = [
    "nix-command"
    "flakes"
    "pipe-operators"
  ];
  programs.nix-ld.enable = true;
  programs.zsh.enable = true;
  fonts.packages = [
    pkgs.dejavu_fonts
    pkgs.nerd-fonts.jetbrains-mono
  ];
  environment.variables.EDITOR = "sm-neovim";
  environment.profiles = lib.mkBefore [ "$HOME/.local/share/factory-runtime" ];
  environment.systemPackages = with pkgs; [
    git
    bash
    curl
    jq
    tools.sm-cli-devtools
    (writers.writeNuBin "factory" /* nu */ ''
      def --wrapped main [...args: string] {
        if (^${coreutils}/bin/id -un) != "${username}" {
          error make {msg: "Run factory as ${username}, without sudo."}
        }
        if not ("${workspace}/factory.nu" | path exists) {
          error make {msg: "Factory CLI missing. Check the workspace mount at ${workspace}."}
        }
        exec ${nushell}/bin/nu --no-config-file ${workspace}/factory.nu ...$args
      }
    '')
  ];

  system.stateVersion = "25.11";
}
