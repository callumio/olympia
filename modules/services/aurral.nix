_: {
  flake.modules.nixos.aurral =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      svc = config.olympia.services.aurral;
      mediaMount = config.olympia.storage.mediaMount;
      libraryDir = "${mediaMount}/library/music";
      stagingDir = "${mediaMount}/music_staging";
    in
    {
      config = {
        age.secrets.aurral-oidc-env = {
          file = ../../secrets/aurral-oidc-env.age;
          mode = "0400";
        };

        services.aurral = {
          enable = true;
          inherit (svc) port;
          environmentFile = config.age.secrets.aurral-oidc-env.path;

          environment = {
            # Aurral downloads into staging; the Organizer plugin moves finished
            # albums into the beets-managed music library.
            LIBRARY_FOLDER = stagingDir;
            FILE_BROWSE_ROOTS = "${stagingDir},${libraryDir}";
            TRUST_PROXY = "true";

            AURRAL_PUBLIC_URL = "https://${svc.host}";
            OIDC_ENABLED = "true";
            OIDC_ISSUER = "https://${config.olympia.services.pocketid.host}";
            OIDC_REDIRECT_URI = "https://${svc.host}/sso/callback";
            OIDC_SCOPES = "openid profile email groups";
            OIDC_GROUPS_CLAIM = "groups";
            OIDC_ADMIN_GROUPS = "media_admin";
            OIDC_ALLOWED_GROUPS = "media_admin,music";
            OIDC_DEFAULT_ROLE = "user";
            OIDC_DOMAIN = "https://${config.olympia.services.pocketid.host}";
            OIDC_ONLY = "true";
          };

          # The Organizer plugin writes into the library folder. It is a
          # read-only folder in Aurral's settings, so Aurral itself leaves its
          # files alone while the plugin can still file downloads there.
          directories = [
            "${mediaMount}/slskd/downloading"
            libraryDir
          ];

          plugins = [ pkgs.aurralPlugins.organizer ];
        };

        # The library is managed on atlas; do not try to chown the NFS mount.
        systemd.tmpfiles.settings."10-aurral" = lib.mkForce { };

        systemd.services.aurral = {
          # The media mount is an automount, so requiring it at startup would
          # force the lazy mount. Let first access trigger it.
          serviceConfig.UMask = lib.mkForce "0002";
        };

        networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
          svc.port
        ];

        services.caddy.virtualHosts.${svc.host}.extraConfig = ''
          reverse_proxy 127.0.0.1:${toString svc.port}
        '';

        olympia.persistence.directories = [ "/var/lib/aurral" ];
      };
    };
}
