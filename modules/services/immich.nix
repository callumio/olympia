_: {
  flake.modules.nixos.immich =
    {
      config,
      lib,
      ...
    }:
    let
      svc = config.olympia.services.immich;
      storage = config.olympia.storage;
      inherit (storage) photosMount;
      mediaLocation = "${photosMount}/immich";
    in
    {
      config = {
        age.secrets.immich-oidc-client-id = {
          file = ../../secrets/immich-oidc-client-id.age;
          mode = "0400";
        };

        age.secrets.immich-oidc-client-secret = {
          file = ../../secrets/immich-oidc-client-secret.age;
          mode = "0400";
        };

        services.immich = {
          enable = true;
          host = "127.0.0.1";
          inherit (svc) port;
          inherit mediaLocation;

          # N100 iGPU for hardware transcoding.
          accelerationDevices = [ "/dev/dri/renderD128" ];

          settings = {
            server.externalDomain = "https://${svc.host}";

            ffmpeg = {
              accel = "qsv";
              accelDecode = true;
              preferredHwDevice = "/dev/dri/renderD128";
            };

            oauth = {
              enabled = true;
              issuerUrl = "https://${config.olympia.services.pocketid.host}";
              clientId._secret = config.age.secrets.immich-oidc-client-id.path;
              clientSecret._secret = config.age.secrets.immich-oidc-client-secret.path;
              scope = "openid email profile groups";
              buttonText = "Sign in with Pocket ID";
              autoRegister = true;
              autoLaunch = false; # TODO:
              mobileOverrideEnabled = true;
              mobileRedirectUri = "https://${svc.host}/api/oauth/mobile-redirect";
            };
          };
        };

        # Match the ownership used on the NFS server so Immich's 0700 managed
        # library remains accessible to the client process.
        users.users.immich.uid = storage.photosUid;
        users.groups.immich.gid = storage.photosGid;
        users.users.immich.extraGroups = [
          "render"
          "video"
        ];

        # As with Jellyfin, PrivateUsers=self drops the supplementary render
        # group, so map UIDs/GIDs 1:1 to keep access to /dev/dri/renderD128.
        systemd.services.immich-server.serviceConfig.PrivateUsers = lib.mkForce "identity";
        systemd.services.immich-machine-learning.serviceConfig.PrivateUsers = lib.mkForce "identity";

        # Directories are created on atlas after the dataset mounts. The NFS
        # automount on hermes is triggered on first access; do not force it at
        # startup.
        systemd.tmpfiles.settings.immich = lib.mkForce { };

        services.caddy.virtualHosts.${svc.host}.extraConfig = ''
          reverse_proxy 127.0.0.1:${toString svc.port} {
            flush_interval -1
          }
        '';

        olympia.persistence.directories = [
          "/var/lib/postgresql"
          "/var/lib/redis-immich"
          "/var/lib/immich"
          "/var/cache/immich"
        ];
      };
    };
}
