{ config, ... }:
let
  caddyModule = config.flake.modules.nixos.caddy;
in
{
  flake.modules.nixos.seerr =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.olympia.seerr;
    in
    {
      imports = [ caddyModule ];

      options.olympia.seerr = {
        host = lib.mkOption {
          type = lib.types.str;
          description = "Public hostname for Seerr.";
        };
      };

      config = lib.mkMerge [
        {
          services.seerr.enable = true;
          services.seerr.port = config.olympia.ports.seerr;

          services.caddy.virtualHosts.${cfg.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString config.services.seerr.port}
          '';
        }
        # Seerr runs as a DynamicUser with StateDirectory=seerr, so the real
        # state lives in /var/lib/private/seerr behind the /var/lib/seerr symlink.
        (lib.optionalAttrs (options.environment ? persistence) {
          environment.persistence.${config.olympia.persistencePath}.directories = [
            "/var/lib/private/seerr"
          ];
        })
      ];
    };
}
