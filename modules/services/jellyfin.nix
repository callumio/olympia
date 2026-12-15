_:

{
  flake.modules.nixos.jellyfin =
    {
      config,
      lib,
      ...
    }:
    let
      svc = config.olympia.services.jellyfin;
    in
    {
      config = lib.mkMerge [
        {
          services.jellyfin.enable = true;

          # Direct tailnet access, alongside the public Caddy vhost. Jellyfin
          # binds 0.0.0.0, so the firewall keeps its HTTP port off the LAN and
          # WAN.
          networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
            svc.port
          ];

          # The library is an NFS automount on hermes, so do not require the
          # mount at startup; the first library access triggers it.

          services.caddy.virtualHosts.${svc.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString svc.port} {
              flush_interval -1
            }
          '';

          olympia.persistence.directories = [ "/var/lib/jellyfin" ];
        }
      ];
    };
}
