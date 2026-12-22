{ lib, ... }:
let
  domain = "coeus.missingham.net";
in
{
  modules.nixos.coeusProxy =
    { config, ... }:
    {
      options.coeus.ports = lib.mkOption {
        type = lib.types.attrsOf lib.types.port;
        readOnly = true;
        default = {
          immich = 64001; # Coeus custom services: 64000–64099.
          t3 = 3773;
          paperclip = 3100;
        };
      };

      config = {
        security.acme = {
          acceptTerms = true;
          certs.${domain} = {
            domain = "*.${domain}";
            inherit (config.user) email;
            dnsProvider = "acme-dns";
            # The local resolver misses TXT records behind the challenge CNAME.
            dnsResolver = "1.1.1.1:53";
          };
        };

        # First issuance registers the account and logs the CNAME to add in Cloudflare.
        systemd.services."acme-order-renew-${domain}".environment = {
          ACME_DNS_API_BASE = "https://auth.acme-dns.io";
          ACME_DNS_STORAGE_PATH = "/var/lib/acme/.lego/accounts/${domain}-acme-dns.json";
        };

        services.caddy = {
          enable = true;
          globalConfig = "auto_https off";
          virtualHosts =
            config.coeus.ports
            |> lib.mapAttrs' (
              name: port:
              lib.nameValuePair "https://${name}.${domain}" {
                listenAddresses = [ "100.83.21.47" ];
                useACMEHost = domain;
                extraConfig = "reverse_proxy 127.0.0.1:${toString port}";
              }
            );
        };

        # The Tailscale address may not be assigned yet at boot.
        systemd.services.caddy = {
          after = [ "tailscaled.service" ];
          serviceConfig.RestartPreventExitStatus = lib.mkForce "";
        };
      };
    };
}
