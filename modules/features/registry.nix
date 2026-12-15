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
              NixOS host that serves the service over the tailnet behind a shared
              Caddy host and path. Null when the service is served locally.
            '';
          };

          homepage = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Whether the service is listed on the Homepage dashboard.";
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
          description = "Music library management";
          icon = "aurral.png";
          group = "Media";
          host = publicHost "music";
          port = ports.aurral;
        };

        jellyfin = {
          name = "Jellyfin";
          description = "Movies, shows, and music";
          icon = "jellyfin.png";
          group = "Media";
          host = publicHost "watch";
          port = ports.jellyfin;
        };

        seerr = {
          name = "Seerr";
          description = "Request movies and shows";
          icon = "seerr.png";
          group = "Media";
          host = publicHost "request";
          port = ports.seerr;
        };

        vaultwarden = {
          name = "Vaultwarden";
          description = "Passwords and secrets";
          icon = "vaultwarden.png";
          group = "Services";
          host = publicHost "vaultwarden";
          port = ports.vaultwarden;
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
              service:
              service.upstreamHost == null || (service.host != null && service.path != "" && service.port != null)
            ) services;
            message = "olympia.services: entries with upstreamHost require host, path, and port.";
          }
        ];
      };
    };
}
