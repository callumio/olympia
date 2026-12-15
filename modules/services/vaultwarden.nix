_:

{
  flake.modules.nixos.vaultwarden =
    {
      config,
      lib,
      ...
    }:
    let
      svc = config.olympia.services.vaultwarden;
      port = config.services.vaultwarden.config.ROCKET_PORT;
    in
    {
      config = lib.mkMerge [
        {
          age.secrets.vaultwarden-env = {
            file = ../../secrets/vaultwarden-env.age;
          };

          services.vaultwarden = {
            enable = true;
            domain = svc.host;
            environmentFile = config.age.secrets.vaultwarden-env.path;

            config = {
              ROCKET_ADDRESS = "127.0.0.1";
              ROCKET_PORT = config.olympia.services.vaultwarden.port;
              SIGNUPS_ALLOWED = false;
              ENABLE_WEBSOCKET = true;
            };
          };

          # Caddy upgrades WebSockets itself, so one reverse_proxy covers the
          # web UI and the /notifications/* endpoints that the nginx example
          # configures separately. X-Real-IP matches Vaultwarden's default
          # IP_HEADER so client IPs are logged and rate-limited correctly.
          services.caddy.virtualHosts.${svc.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString port} {
              header_up X-Real-IP {remote_host}
            }
          '';

          olympia.persistence.directories = [ "/var/lib/vaultwarden" ];
        }
      ];
    };
}
