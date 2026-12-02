_:

{
  flake.modules.nixos.jellyfin =
    {
      config,
      lib,
      options,
      ...
    }:
    {
      config = lib.mkMerge [
        {
          services.jellyfin.enable = true;

          # Direct tailnet access, alongside the public Caddy vhost. Jellyfin
          # binds 0.0.0.0, so the firewall keeps 8096 off the LAN and WAN.
          networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 8096 ];

          # The library is an NFS automount on hermes. Make sure Jellyfin waits
          # for the mount so the first library scan does not race it.
          systemd.services.jellyfin.unitConfig.RequiresMountsFor = [ "/media" ];
        }
        (lib.optionalAttrs (options.environment ? persistence) {
          environment.persistence.${config.olympia.persistencePath}.directories = [
            "/var/lib/jellyfin"
          ];
        })
      ];
    };
}
