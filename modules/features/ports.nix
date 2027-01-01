_:

{
  flake.modules.nixos.ports = { lib, ... }: {
    options.olympia.ports = {
      jellyfin = lib.mkOption {
        type = lib.types.port;
        default = 8096;
        description = "Jellyfin HTTP port. Jellyfin has no NixOS port option, so this drives Caddy, the firewall, and the ACL.";
      };

      sonarr = lib.mkOption {
        type = lib.types.port;
        default = 8989;
        description = "Sonarr web UI/API port.";
      };

      radarr = lib.mkOption {
        type = lib.types.port;
        default = 7878;
        description = "Radarr web UI/API port.";
      };

      prowlarr = lib.mkOption {
        type = lib.types.port;
        default = 9696;
        description = "Prowlarr web UI/API port.";
      };

      bazarr = lib.mkOption {
        type = lib.types.port;
        default = 6767;
        description = "Bazarr web UI/API port.";
      };

      qui = lib.mkOption {
        type = lib.types.port;
        default = 5252;
        description = "qui WebUI port and qBittorrent's exposed WebUI port.";
      };

      qbittorrentInternal = lib.mkOption {
        type = lib.types.port;
        default = 8085;
        description = "qBittorrent native WebUI port used internally by qui and the *arr download clients.";
      };

      slskd = lib.mkOption {
        type = lib.types.port;
        default = 5030;
        description = "slskd web UI/API port.";
      };

      slimserver = lib.mkOption {
        type = lib.types.port;
        default = 9000;
        description = "Slimserver web UI port. Slimserver has no NixOS port option, so this drives the firewall and ACL.";
      };

      slimserverSlimproto = lib.mkOption {
        type = lib.types.port;
        default = 3483;
        description = "Slimserver slimproto TCP/UDP discovery port.";
      };

      slimserverCli = lib.mkOption {
        type = lib.types.port;
        default = 9090;
        description = "Slimserver CLI port.";
      };

      aurral = lib.mkOption {
        type = lib.types.port;
        default = 3001;
        description = "Aurral web UI/API port.";
      };

      seerr = lib.mkOption {
        type = lib.types.port;
        default = 5055;
        description = "Seerr web UI port.";
      };

      vaultwarden = lib.mkOption {
        type = lib.types.port;
        default = 8222;
        description = "Vaultwarden HTTP port.";
      };

      pocketid = lib.mkOption {
        type = lib.types.port;
        default = 1411;
        description = "Pocket ID OIDC provider HTTP port.";
      };

      immich = lib.mkOption {
        type = lib.types.port;
        default = 2283;
        description = "Immich HTTP port.";
      };

      flaresolverr = lib.mkOption {
        type = lib.types.port;
        default = 8191;
        description = "FlareSolverr HTTP port.";
      };

      nfs = lib.mkOption {
        type = lib.types.port;
        default = 2049;
        description = "NFS server port used by the tailnet and LAN firewall rules.";
      };

      ssh = lib.mkOption {
        type = lib.types.port;
        default = 22;
        description = "OpenSSH and Tailscale SSH port.";
      };
    };
  };
}
