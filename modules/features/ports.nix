_:

{
  flake.modules.nixos.ports = { lib, ... }: {
    options.olympia.ports = {
      jellyfin = lib.mkOption {
        type = lib.types.port;
        default = 8096;
      };

      sonarr = lib.mkOption {
        type = lib.types.port;
        default = 8989;
      };

      radarr = lib.mkOption {
        type = lib.types.port;
        default = 7878;
      };

      prowlarr = lib.mkOption {
        type = lib.types.port;
        default = 9696;
      };

      bazarr = lib.mkOption {
        type = lib.types.port;
        default = 6767;
      };

      qui = lib.mkOption {
        type = lib.types.port;
        default = 5252;
      };

      qbittorrentInternal = lib.mkOption {
        type = lib.types.port;
        default = 8085;
      };

      flaresolverr = lib.mkOption {
        type = lib.types.port;
        default = 8191;
      };

      slskd = lib.mkOption {
        type = lib.types.port;
        default = 5030;
      };

      slimserver = lib.mkOption {
        type = lib.types.port;
        default = 9000;
      };

      slimserverSlimproto = lib.mkOption {
        type = lib.types.port;
        default = 3483;
      };

      slimserverCli = lib.mkOption {
        type = lib.types.port;
        default = 9090;
      };

      aurral = lib.mkOption {
        type = lib.types.port;
        default = 3001;
      };

      seerr = lib.mkOption {
        type = lib.types.port;
        default = 5055;
      };

      vaultwarden = lib.mkOption {
        type = lib.types.port;
        default = 8222;
      };

      nfs = lib.mkOption {
        type = lib.types.port;
        default = 2049;
      };

      ssh = lib.mkOption {
        type = lib.types.port;
        default = 22;
      };
    };
  };
}
