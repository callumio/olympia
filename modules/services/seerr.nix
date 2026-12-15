_:

{
  flake.modules.nixos.seerr =
    {
      config,
      lib,
      ...
    }:
    let
      svc = config.olympia.services.seerr;
    in
    {
      config = lib.mkMerge [
        {
          services.seerr.enable = true;
          services.seerr.port = svc.port;

          services.caddy.virtualHosts.${svc.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString config.services.seerr.port}
          '';

          # Homepage on heimdall polls the Seerr API over the tailnet.
          networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ svc.port ];

          # Seerr runs as a DynamicUser with StateDirectory=seerr, so the real
          # state lives in /var/lib/private/seerr behind the /var/lib/seerr symlink.
          olympia.persistence.directories = [ "/var/lib/private/seerr" ];
        }
      ];
    };
}
