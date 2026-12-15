{ config, ... }:

let
  caddyModule = config.flake.modules.nixos.caddy;
in
{
  flake.modules.nixos.jellyfin =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.olympia.jellyfin;
    in
    {
      imports = [ caddyModule ];

      options.olympia.jellyfin = {
        host = lib.mkOption {
          type = lib.types.str;
          description = "Public hostname used by Jellyfin.";
        };
      };

      config = lib.mkMerge [
        {
          services.jellyfin.enable = true;

          # Direct tailnet access, alongside the public Caddy vhost. Jellyfin
          # binds 0.0.0.0, so the firewall keeps its HTTP port off the LAN and
          # WAN.
          networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
            config.olympia.ports.jellyfin
          ];

          # The library is an NFS automount on hermes. Make sure Jellyfin waits
          # for the mount so the first library scan does not race it.
          systemd.services.jellyfin.unitConfig.RequiresMountsFor = [
            config.olympia.storage.mediaMount
          ];

          services.caddy.virtualHosts.${cfg.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString config.olympia.ports.jellyfin} {
              flush_interval -1
            }
          '';
        }
        (lib.optionalAttrs (options.environment ? persistence) {
          environment.persistence.${config.olympia.persistencePath}.directories = [
            "/var/lib/jellyfin"
          ];
        })
      ];
    };
}
