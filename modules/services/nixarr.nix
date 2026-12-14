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

      # Bazarr's base URL is only editable through its persisted config file.
      # Keep it in sync with the subpath Caddy exposes on heimdall.
      bazarrBaseUrlScript = pkgs.writeText "set-bazarr-base-url.py" ''
        import os
        import sys
        import yaml

        path, base_url = sys.argv[1], sys.argv[2]
        data = {}
        if os.path.exists(path):
            with open(path, encoding="utf-8") as f:
                data = yaml.safe_load(f) or {}

        general = data.get("general")
        if not isinstance(general, dict):
            general = {}
            data["general"] = general

        if general.get("base_url") != base_url:
            general["base_url"] = base_url
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                yaml.safe_dump(data, f, sort_keys=False)
      '';

      bazarrPython = pkgs.python3.withPackages (ps: [ ps.pyyaml ]);
    in
    {
      imports = [
        inputs.nixarr.nixosModules.default
      ];

      nixarr = {
        enable = true;

        # Media and persistent state live on the tank/persist datasets.
        mediaDir = "/tank/media";
        stateDir = "/persist/nixarr";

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
                port = 8085;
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
                port = 8085;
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
          qui.enable = true;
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

      # Nixarr's settings-sync uses the local APIs without authentication.
      services.sonarr.settings.auth.required = "DisabledForLocalAddresses";
      services.radarr.settings.auth.required = "DisabledForLocalAddresses";
      services.prowlarr.settings.auth.required = "DisabledForLocalAddresses";

      # Serve every *arr UI under its own path so Caddy on heimdall can
      # reverse proxy media.cleslie.uk/<name> without rewriting responses.
      services.sonarr.settings.server.urlBase = "/sonarr";
      services.radarr.settings.server.urlBase = "/radarr";
      services.prowlarr.settings.server.urlBase = "/prowlarr";

      # Bazarr only reads its base URL from config.yaml.
      systemd.services.bazarr.preStart = ''
        ${bazarrPython}/bin/python ${bazarrBaseUrlScript} \
          ${config.nixarr.bazarr.stateDir}/config/config.yaml /bazarr
      '';

      # qui supports a configurable base URL; keep it under /qui/.
      systemd.services.qui.environment = lib.mkIf config.nixarr.qbittorrent.qui.enable {
        QUI__BASE_URL = "/qui/";
      };

      systemd.tmpfiles.rules = [
        "d /persist/nixarr 0755 root root - -"
      ];

      # Nixarr's tmpfiles rules can run before the tank/media dataset is
      # mounted, so the real dataset may not get the library directories (or
      # may still have old ownership). Recreate them after the mount instead.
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
        unitConfig.RequiresMountsFor = [ "/tank/media" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
        };
        script = ''
          ${pkgs.coreutils}/bin/install -d -o root -g media -m 2775 \
            /tank/media \
            /tank/media/library \
            /tank/media/library/shows \
            /tank/media/library/movies
          ${pkgs.coreutils}/bin/install -d -o root -g media -m 0775 \
            /tank/media/library/music

          for dir in \
            /tank/media/qbittorrent \
            /tank/media/qbittorrent/.incomplete \
            /tank/media/qbittorrent/.watch \
            /tank/media/qbittorrent/manual \
            /tank/media/qbittorrent/radarr \
            /tank/media/qbittorrent/sonarr \
            /tank/media/qbittorrent/shelfmark; do
            ${pkgs.coreutils}/bin/install -d -o qbittorrent -g media -m 2775 "$dir"
          done

          ${pkgs.coreutils}/bin/install -d -o slskd -g media -m 2775 \
            /tank/media/slskd \
            /tank/media/slskd/downloading \
            /tank/media/slskd/incomplete

          # slskd previously created 0755 folders, which left the media group
          # unable to delete imported downloads over NFS. Repair existing
          # entries; new ones use slskd's 0002 umask.
          ${pkgs.findutils}/bin/find /tank/media/slskd \
            -exec chgrp media {} +
          ${pkgs.findutils}/bin/find /tank/media/slskd \
            -type d -exec chmod g+rwxs {} +
          ${pkgs.findutils}/bin/find /tank/media/slskd \
            -type f -exec chmod g+rw {} +
        '';
      };

      # qBittorrent otherwise creates group-readable-only files.
      systemd.services.qbittorrent.serviceConfig.UMask = "0002";

      age.secrets.wg-conf = {
        file = ../../secrets/wg-conf.age;
        mode = "0400";
      };

      # FlareSolverr is used by Prowlarr only. It listens locally; Prowlarr is
      # configured with http://127.0.0.1:8191 under Indexer Proxies.
      services.flaresolverr.enable = true;

      # Nixarr's private web UIs. qBittorrent's own WebUI stays internal to
      # 127.0.0.1:8085; users get qui on 5252.
      networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
        8989 # Sonarr
        7878 # Radarr
        9696 # Prowlarr
        6767 # Bazarr
        5252 # qui
      ];
    };
}
