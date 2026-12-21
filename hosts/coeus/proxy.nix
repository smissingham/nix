{ lib, ... }:
let
  domain = "coeus.missingham.net";
  routes = {
    t3 = 3773;
    paperclip = 3774;
    akuna = 9876;
  };
in
{
  modules.nixos.coeusProxy =
    { config, ... }:
    {
      security.acme = {
        acceptTerms = true;
        certs.${domain} = {
          domain = "*.${domain}";
          inherit (config.user) email;
          dnsProvider = "cloudflare";
          credentialFiles.CF_DNS_API_TOKEN_FILE = "/etc/secrets/cloudflare-dns-token";
        };
      };

      services.caddy = {
        enable = true;
        globalConfig = "auto_https off";
        virtualHosts =
          routes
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
}
