_:

{
  flake.modules.nixos.vaultwarden =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.olympia.vaultwarden;
      port = config.services.vaultwarden.config.ROCKET_PORT;
    in
    {
      options.olympia.vaultwarden = {
        host = lib.mkOption {
          type = lib.types.str;
          description = "Public hostname for Vaultwarden.";
        };
      };

      config = lib.mkMerge [
        {
          age.secrets.vaultwarden-env = {
            file = ../../secrets/vaultwarden-env.age;
          };

          services.vaultwarden = {
            enable = true;
            domain = cfg.host;
            environmentFile = config.age.secrets.vaultwarden-env.path;

            config = {
              ROCKET_ADDRESS = "127.0.0.1";
              ROCKET_PORT = config.olympia.ports.vaultwarden;
              SIGNUPS_ALLOWED = false;
              ENABLE_WEBSOCKET = true;
            };
          };

          # Caddy upgrades WebSockets itself, so one reverse_proxy covers the
          # web UI and the /notifications/* endpoints that the nginx example
          # configures separately. X-Real-IP matches Vaultwarden's default
          # IP_HEADER so client IPs are logged and rate-limited correctly.
          services.caddy.virtualHosts.${cfg.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString port} {
              header_up X-Real-IP {remote_host}
            }
          '';

          olympia.persistence.directories = [ "/var/lib/vaultwarden" ];
        }
      ];
    };
}
