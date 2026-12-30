_:

{
  flake.modules.nixos.pocket-id =
    {
      config,
      ...
    }:
    let
      svc = config.olympia.services.pocketid;
    in
    {
      config = {
        age.secrets.pocket-id-encryption-key = {
          file = ../../secrets/pocket-id-encryption-key.age;
          mode = "0400";
        };

        services.pocket-id = {
          enable = true;

          credentials.ENCRYPTION_KEY = config.age.secrets.pocket-id-encryption-key.path;

          settings = {
            APP_URL = "https://${svc.host}";

            # Caddy runs on the same host, so token, userinfo, and JWKS
            # requests stay on loopback while browsers keep using APP_URL.
            INTERNAL_APP_URL = "http://127.0.0.1:${toString svc.port}";

            TRUST_PROXY = true;
            HOST = "127.0.0.1";
            PORT = svc.port;
            ANALYTICS_DISABLED = true;
            VERSION_CHECK_DISABLED = true;
          };
        };

        services.caddy.virtualHosts.${svc.host}.extraConfig = ''
          reverse_proxy 127.0.0.1:${toString svc.port}
        '';

        # Impermanence creates the bind-mounted directory root-owned, and the
        # upstream module's tmpfiles "d" rule does not adjust an existing
        # directory. Fix ownership before Pocket ID starts.
        systemd.tmpfiles.rules = [
          "z ${config.services.pocket-id.dataDir} 0755 ${config.services.pocket-id.user} ${config.services.pocket-id.group}"
        ];

        olympia.persistence.directories = [ "/var/lib/pocket-id" ];
      };
    };
}
