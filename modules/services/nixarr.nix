{ inputs, ... }: {
  flake.modules.nixos.nixarr =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      # qBittorrent's internal API lives on the VPN namespace bridge when
      # confinement is enabled, and on localhost otherwise.
      qbitHost = if config.nixarr.qbittorrent.vpn.enable then "192.168.15.1" else "127.0.0.1";

      mediaDir = config.olympia.storage.mediaPath;
      stateDir = "${config.olympia.persistencePath}/nixarr";
    in
    {
      imports = [
        inputs.nixarr.nixosModules.default
      ];

      nixarr = {
        enable = true;

        # Media and persistent state live on the tank/persist datasets.
        inherit mediaDir stateDir;

        vpn = {
          enable = true;
          wgConf = config.age.secrets.wg-conf.path;
        };

        sonarr = {
          enable = true;
          settings-sync.downloadClients = [
            {
              name = "qBittorrent";
              implementation = "QBittorrent";
              fields = {
                host = qbitHost;
                port = config.olympia.ports.qbittorrentInternal;
                useSsl = false;
                tvCategory = "sonarr";
              };
            }
          ];
        };

        radarr = {
          enable = true;
          settings-sync.downloadClients = [
            {
              name = "qBittorrent";
              implementation = "QBittorrent";
              fields = {
                host = qbitHost;
                port = config.olympia.ports.qbittorrentInternal;
                useSsl = false;
                movieCategory = "radarr";
              };
            }
          ];
        };

        prowlarr = {
          enable = true;
          settings-sync.enable-nixarr-apps = true;
        };

        bazarr = {
          enable = true;
          settings-sync = {
            sonarr = {
              enable = true;
              config.base_url = "/sonarr";
            };
            radarr = {
              enable = true;
              config.base_url = "/radarr";
            };
          };
        };

        qbittorrent = {
          enable = true;
          qui = {
            enable = true;
            internalPort = config.olympia.ports.qbittorrentInternal;
          };
          webuiPort = config.olympia.services.qui.port;
          vpn.enable = true;
          peerPort = 34114;
          # No forwarded peer port from the VPN provider. qBittorrent will
          # still download/seed outbound, but it will not be connectable.
        };

        recyclarr = {
          enable = true;
          configuration = {
            sonarr.series = {
              base_url = "http://127.0.0.1:8989/sonarr";
              api_key = "!env_var SONARR_API_KEY";

              # Use TRaSH's recommended file sizes for series.
              quality_definition.type = "series";

              quality_profiles = [
                {
                  # TRaSH "WEB-1080p".
                  trash_id = "72dae194fc92bf828f32cde7744e51a1";
                  reset_unmatched_scores.enabled = true;
                }
              ];

              # The Golden Rule: 1080p should be x264, but x265 is acceptable
              # when it carries HDR/DV.
              custom_format_groups.add = [
                {
                  trash_id = "158188097a58d7687dee647e04af0da3"; # [Optional] Golden Rule HD
                  exclude = [
                    "47435ece6b99a0b477caf360e79ba0bb" # x265 (HD)
                  ];
                  select = [
                    "9b64dff695c2115facf1b6ea59c9bd07" # x265 (no HDR/DV)
                  ];
                }
              ];
            };

            radarr.movies = {
              base_url = "http://127.0.0.1:7878/radarr";
              api_key = "!env_var RADARR_API_KEY";

              # Use TRaSH's recommended file sizes for movies.
              quality_definition.type = "movie";

              quality_profiles = [
                {
                  # TRaSH "Remux + WEB 1080p".
                  trash_id = "9ca12ea80aa55ef916e3751f4b874151";
                  reset_unmatched_scores.enabled = true;
                }
                {
                  # TRaSH "Remux + WEB 2160p".
                  trash_id = "fd161a61e3ab826d3a22d53f935696dd";
                  reset_unmatched_scores.enabled = true;
                }
              ];

              # The Golden Rule for the 1080p profile: 1080p should be x264,
              # but x265 is acceptable when it carries HDR/DV. The 2160p
              # profile inherits the UHD Golden Rule (x265 (no HDR/DV)) and
              # the other recommended groups from the guide.
              custom_format_groups.add = [
                {
                  trash_id = "f8bf8eab4617f12dfdbd16303d8da245"; # [Optional] Golden Rule HD
                  exclude = [
                    "dc98083864ea246d05a42df0d05f81cc" # x265 (HD)
                  ];
                  select = [
                    "839bea857ed2c0a8e084f3cbdbd65ecb" # x265 (no HDR/DV)
                  ];
                }
              ];
            };
          };
        };
      };

      # Authentication is handled by Caddy Security in front of the public
      # media host. API calls still require the app API key.
      services.sonarr.settings.auth.method = "External";
      services.radarr.settings.auth.method = "External";
      services.prowlarr.settings.auth.method = "External";

      # Nixarr's settings-sync uses the local APIs with their API keys, and
      # its assertions expect auth.required to allow local API access.
      services.sonarr.settings.auth.required = "DisabledForLocalAddresses";
      services.radarr.settings.auth.required = "DisabledForLocalAddresses";
      services.prowlarr.settings.auth.required = "DisabledForLocalAddresses";

      # Web UI/API ports, shared with Caddy and the firewall.
      services.sonarr.settings.server.port = config.olympia.services.sonarr.port;
      services.radarr.settings.server.port = config.olympia.services.radarr.port;
      services.prowlarr.settings.server.port = config.olympia.services.prowlarr.port;
      services.bazarr.settings.general.port = config.olympia.services.bazarr.port;

      # Serve every *arr UI under its own path so Caddy on heimdall can
      # reverse proxy media.cleslie.uk/<name> without rewriting responses.
      services.sonarr.settings.server.urlBase = "/sonarr";
      services.radarr.settings.server.urlBase = "/radarr";
      services.prowlarr.settings.server.urlBase = "/prowlarr";

      # Bazarr reads config through Dynaconf, which lets DYNACONF_* env vars
      # override the persisted config.yaml without mutating it.
      systemd.services.bazarr.environment = lib.mkIf config.nixarr.bazarr.enable {
        DYNACONF_GENERAL__BASE_URL = "/bazarr";
      };

      # qui supports a configurable base URL via its own env prefix. Caddy
      # Security handles authentication on the public media host, so only allow
      # local and tailnet peers (Caddy and Homepage on heimdall) to skip login.
      systemd.services.qui.environment = lib.mkIf config.nixarr.qbittorrent.qui.enable {
        QUI__BASE_URL = "/qui/";
        QUI__AUTH_DISABLED = "true";
        QUI__I_ACKNOWLEDGE_THIS_IS_A_BAD_IDEA = "true";
        QUI__AUTH_DISABLED_ALLOWED_CIDRS = "127.0.0.1/32,::1/128,${config.olympia.mesh.tailnetCidr}";
      };

      systemd.tmpfiles.rules = [
        "d ${stateDir} 0755 root root - -"
      ];

      # Nixarr's tmpfiles rules can run before the media dataset is mounted,
      # so the real dataset may not get the library directories (or may still
      # have old ownership). Recreate them after the mount instead.
      systemd.services.nixarr-media-library = {
        description = "Ensure nixarr media library permissions";
        wantedBy = [ "multi-user.target" ];
        before = [
          "sonarr.service"
          "radarr.service"
          "qbittorrent.service"
          "bazarr.service"
          "slskd.service"
        ];
        unitConfig.RequiresMountsFor = [ mediaDir ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          ${pkgs.coreutils}/bin/install -d -o root -g media -m 2775 \
            ${mediaDir} \
            ${mediaDir}/library \
            ${mediaDir}/library/shows \
            ${mediaDir}/library/movies
          ${pkgs.coreutils}/bin/install -d -o root -g media -m 2775 \
            ${mediaDir}/library/music \
            ${mediaDir}/music_staging

          for dir in \
            ${mediaDir}/qbittorrent \
            ${mediaDir}/qbittorrent/.incomplete \
            ${mediaDir}/qbittorrent/.watch \
            ${mediaDir}/qbittorrent/manual \
            ${mediaDir}/qbittorrent/radarr \
            ${mediaDir}/qbittorrent/sonarr \
            ${mediaDir}/qbittorrent/shelfmark; do
            ${pkgs.coreutils}/bin/install -d -o qbittorrent -g media -m 2775 "$dir"
          done

          ${pkgs.coreutils}/bin/install -d -o slskd -g media -m 2775 \
            ${mediaDir}/slskd \
            ${mediaDir}/slskd/downloading \
            ${mediaDir}/slskd/incomplete

          # slskd previously created 0755 folders, which left the media group
          # unable to delete imported downloads over NFS. Repair existing
          # entries; new ones use slskd's 0002 umask. Also repair the music
          # library and staging area so the Organizer plugin can write and
          # clean up files originally created by Aurral.
          for dir in \
            ${mediaDir}/slskd \
            ${mediaDir}/library/music \
            ${mediaDir}/music_staging; do
            ${pkgs.findutils}/bin/find "$dir" -exec chgrp media {} +
            ${pkgs.findutils}/bin/find "$dir" -type d -exec chmod g+rwxs {} +
            ${pkgs.findutils}/bin/find "$dir" -type f -exec chmod g+rw {} +
          done
        '';
      };

      # qBittorrent otherwise creates group-readable-only files.
      systemd.services.qbittorrent.serviceConfig.UMask = "0002";

      age.secrets.wg-conf = {
        file = ../../secrets/wg-conf.age;
        mode = "0400";
      };

      # FlareSolverr is used by Prowlarr only. It listens locally; Prowlarr is
      # configured with it under Indexer Proxies.
      services.flaresolverr.enable = true;
      services.flaresolverr.port = config.olympia.ports.flaresolverr;

      # Nixarr's private web UIs. qBittorrent's own WebUI stays internal to
      # 127.0.0.1:8085; users get qui on 5252.
      networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
        config.olympia.services.sonarr.port # Sonarr
        config.olympia.services.radarr.port # Radarr
        config.olympia.services.prowlarr.port # Prowlarr
        config.olympia.services.bazarr.port # Bazarr
        config.olympia.services.qui.port # qui
      ];
    };
}
