_: {
  flake.modules.nixos.registry =
    {
      config,
      lib,
      ...
    }:
    let
      publicDomain = config.olympia.mesh.publicDomain;
      ports = config.olympia.ports;

      publicHost = subdomain: "${subdomain}.${publicDomain}";
      mediaHost = publicHost "media";

      serviceType = lib.types.submodule {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Display name used by the Homepage dashboard.";
          };

          description = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "Short description shown on the Homepage dashboard.";
          };

          icon = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Homepage icon name or URL.";
          };

          group = lib.mkOption {
            type = lib.types.str;
            default = "Services";
            description = "Homepage group.";
          };

          host = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Public hostname serving this service. Null for internal-only services.";
          };

          path = lib.mkOption {
            type = lib.types.str;
            default = "";
            description = "Optional URL path prefix when the service shares a public host.";
          };

          port = lib.mkOption {
            type = lib.types.nullOr lib.types.port;
            default = null;
            description = "Internal port used by the service, when applicable.";
          };

          upstreamHost = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = ''
              NixOS host that serves the service over the tailnet. Used to build
              internal Caddy routes for shared public hosts and Homepage widget
              URLs. Null when the service is local to the dashboard host.
            '';
          };

          homepage = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether the service is listed on the Homepage dashboard.";
          };

          widget = lib.mkOption {
            type = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
            default = null;
            description = ''
              Optional Homepage service widget configuration. The widget URL is
              derived from host/path/port/upstreamHost; use
              {{HOMEPAGE_VAR_*}} placeholders for secrets.
            '';
          };
        };
      };

      registry = {
        homepage = {
          name = "Homepage";
          description = "Service dashboard";
          icon = "homepage.png";
          group = "Infrastructure";
          host = publicHost "home";
          homepage = false;
          port = null;
        };

        aurral = {
          name = "Aurral";
          description = "Music player and discovery";
          icon = "aurral.png";
          group = "Media";
          host = publicHost "music";
          port = ports.aurral;
          upstreamHost = "hermes";
        };

        jellyfin = {
          name = "Jellyfin";
          description = "Movies and shows";
          icon = "jellyfin.png";
          group = "Media";
          host = publicHost "watch";
          port = ports.jellyfin;
          upstreamHost = "hermes";
          widget = {
            type = "jellyfin";
            version = 2;
            key = "{{HOMEPAGE_VAR_JELLYFIN_API_KEY}}";
            fields = [
              "movies"
              "series"
              "episodes"
            ];
            enableBlocks = true;
            enableNowPlaying = false;
            enableMediaControl = false;
          };
        };

        seerr = {
          name = "Seerr";
          description = "Request movies and shows";
          icon = "seerr.png";
          group = "Media";
          host = publicHost "request";
          port = ports.seerr;
          upstreamHost = "hermes";
          widget = {
            type = "seerr";
            key = "{{HOMEPAGE_VAR_SEERR_API_KEY}}";
            fields = [
              "pending"
              "approved"
              "available"
              "completed"
              "processing"
              "issues"
            ];
          };
        };

        vaultwarden = {
          name = "Vaultwarden";
          description = "Passwords and secrets";
          icon = "vaultwarden.png";
          group = "Services";
          host = publicHost "vaultwarden";
          port = ports.vaultwarden;
          upstreamHost = "hermes";
        };

        immich = {
          name = "Immich";
          description = "Photos and videos";
          icon = "immich.png";
          group = "Media";
          host = publicHost "photos";
          port = ports.immich;
          upstreamHost = "hermes";
        };

        pocketid = {
          name = "Pocket ID";
          description = "Passkeys and single sign-on";
          icon = "pocket-id.png";
          group = "Infrastructure";
          host = publicHost "auth";
          port = ports.pocketid;
        };

        sonarr = {
          name = "Sonarr";
          description = "TV show management";
          icon = "sonarr.png";
          group = "Management";
          host = mediaHost;
          path = "/sonarr";
          port = ports.sonarr;
          upstreamHost = "atlas";
          widget = {
            type = "sonarr";
            key = "{{HOMEPAGE_VAR_SONARR_API_KEY}}";
            enableQueue = true;
          };
        };

        radarr = {
          name = "Radarr";
          description = "Movie management";
          icon = "radarr.png";
          group = "Management";
          host = mediaHost;
          path = "/radarr";
          port = ports.radarr;
          upstreamHost = "atlas";
          widget = {
            type = "radarr";
            key = "{{HOMEPAGE_VAR_RADARR_API_KEY}}";
            enableQueue = true;
          };
        };

        prowlarr = {
          name = "Prowlarr";
          description = "Indexer management";
          icon = "prowlarr.png";
          group = "Management";
          host = mediaHost;
          path = "/prowlarr";
          port = ports.prowlarr;
          upstreamHost = "atlas";
          widget = {
            type = "prowlarr";
            key = "{{HOMEPAGE_VAR_PROWLARR_API_KEY}}";
          };
        };

        bazarr = {
          name = "Bazarr";
          description = "Subtitle management";
          icon = "bazarr.png";
          group = "Management";
          host = mediaHost;
          path = "/bazarr";
          port = ports.bazarr;
          upstreamHost = "atlas";
          widget = {
            type = "bazarr";
            key = "{{HOMEPAGE_VAR_BAZARR_API_KEY}}";
          };
        };

        qui = {
          name = "qui";
          description = "Torrent management";
          icon = "qui.png";
          group = "Downloads";
          host = mediaHost;
          path = "/qui";
          port = ports.qui;
          upstreamHost = "atlas";
          widget = {
            type = "qui";
            key = "{{HOMEPAGE_VAR_QUI_API_KEY}}";
            fields = [
              "leech"
              "download"
              "seed"
              "upload"
            ];
          };
        };

        slskd = {
          name = "slskd";
          description = "Soulseek downloads";
          icon = "slskd.png";
          group = "Downloads";
          host = mediaHost;
          path = "/slskd";
          port = ports.slskd;
          upstreamHost = "atlas";
          widget = {
            type = "slskd";
            key = "{{HOMEPAGE_VAR_SLSKD_API_KEY}}";
            fields = [
              "slskStatus"
              "downloads"
              "uploads"
              "sharedFiles"
            ];
          };
        };

        headscale = {
          name = "Headscale";
          description = "Tailnet coordination";
          icon = "headscale.png";
          group = "Infrastructure";
          host = config.olympia.mesh.headscaleHost;
          homepage = false;
          port = null;
        };

        hetm = {
          name = "hetm";
          description = "Headscale pre-auth key minter";
          icon = null;
          group = "Infrastructure";
          host = publicHost "hetm";
          homepage = false;
          port = null;
        };
      };

      services = lib.attrValues config.olympia.services;

      publicAddresses = map (service: "${service.host}${service.path}") (
        lib.filter (service: service.host != null) services
      );
    in
    {
      options.olympia.services = lib.mkOption {
        type = lib.types.attrsOf serviceType;
        default = { };
        description = ''
          Central service registry. Domains, paths, ports, and dashboard metadata
          are declared here once and consumed by service modules, Caddy, and the
          Homepage dashboard.
        '';
      };

      config = {
        olympia.services = registry;

        assertions = [
          {
            assertion = builtins.length publicAddresses == builtins.length (lib.unique publicAddresses);
            message = "olympia.services: duplicate public host/path entry in the service registry.";
          }
          {
            assertion = lib.all (
              service: service.path == "" || (lib.hasPrefix "/" service.path && !(lib.hasSuffix "/" service.path))
            ) services;
            message = "olympia.services: path must be empty or start with '/' and must not end with '/'.";
          }
          {
            assertion = lib.all (
              service: service.upstreamHost == null || (service.host != null && service.port != null)
            ) services;
            message = "olympia.services: entries with upstreamHost require host and port.";
          }
          {
            assertion = lib.all (service: service.path == "" || service.upstreamHost != null) services;
            message = "olympia.services: entries with a shared path require upstreamHost.";
          }
          {
            assertion = lib.all (
              service: service.widget == null || (service.host != null && service.port != null)
            ) services;
            message = "olympia.services: entries with a Homepage widget require host and port.";
          }
        ];
      };
    };
}
