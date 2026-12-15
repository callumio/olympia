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

      slskd = lib.mkOption {
        type = lib.types.port;
        default = 5030;
      };

      slimserver = lib.mkOption {
        type = lib.types.port;
        default = 9000;
      };

      aurral = lib.mkOption {
        type = lib.types.port;
        default = 3001;
      };
    };
  };
}
