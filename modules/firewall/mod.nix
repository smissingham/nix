{ lib, ... }:
{
  modules.nixos.firewall =
    { config, ... }:
    let
      cfg = config.firewall;
    in
    {
      options.firewall.allowedTCPPorts = lib.mkOption {
        type = lib.types.listOf lib.types.port;
        default = [ ];
        description = "TCP ports to allow through the host firewall.";
      };

      config.networking.firewall.allowedTCPPorts = cfg.allowedTCPPorts;
    };

  modules.darwin.firewall = {
    networking.applicationFirewall = {
      enable = true;
      enableStealthMode = true;
    };

    # Retire the PF anchor appended by earlier generations without reloading unrelated rules.
    system.activationScripts.extraActivation.text = lib.mkAfter ''
      if /usr/bin/grep -Fxq 'anchor "nix-firewall"' /etc/pf.conf; then
        /sbin/pfctl -q -a nix-firewall -F rules
        /usr/bin/sed -i "" -e '/^anchor "nix-firewall"$/d' \
          -e '/^load anchor "nix-firewall" from "\/etc\/pf\.anchors\/nix-firewall"$/d' /etc/pf.conf
      fi
    '';
  };
}
