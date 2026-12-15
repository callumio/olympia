_:

{
  flake.modules.nixos.jellyfin =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.olympia.jellyfin;
    in
    {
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

          # The library is an NFS automount on hermes, so do not require the
          # mount at startup; the first library access triggers it.

          services.caddy.virtualHosts.${cfg.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString config.olympia.ports.jellyfin} {
              flush_interval -1
            }
          '';

          olympia.persistence.directories = [ "/var/lib/jellyfin" ];
        }
      ];
    };
}
