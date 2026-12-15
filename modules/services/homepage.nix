_:

{
  flake.modules.nixos.homepage =
    {
      config,
      lib,
      ...
    }:
    let
      cfg = config.olympia.homepage;

      entryType = lib.types.submodule {
        options = {
          enable = lib.mkOption {
            type = lib.types.nullOr lib.types.bool;
            default = null;
            description = "Whether to show this service on Homepage. Defaults to the service registry setting.";
          };

          name = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Display name. Defaults to the registry name.";
          };

          href = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Link target. Defaults to the registry host and path.";
          };

          description = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Short description shown under the service name.";
          };

          icon = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Homepage icon name or URL.";
          };

          group = lib.mkOption {
            type = lib.types.nullOr lib.types.str;
            default = null;
            description = "Homepage group. Defaults to the registry group.";
          };

          settings = lib.mkOption {
            type = lib.types.attrsOf lib.types.anything;
            default = { };
            description = "Extra Homepage service settings merged into the entry.";
          };
        };
      };

      services = lib.filterAttrs (_: service: service.host != null) config.olympia.services;

      entryIds = lib.unique (builtins.attrNames services ++ builtins.attrNames cfg.entries);

      mkEntry =
        id:
        let
          service = services.${id} or null;
          entry = cfg.entries.${id} or { };
          enabled =
            if entry.enable or null != null then
              entry.enable
            else if service != null then
              service.homepage
            else
              true;
          name =
            if entry.name or null != null then
              entry.name
            else if service != null then
              service.name
            else
              id;
          href =
            if entry.href or null != null then
              entry.href
            else if service != null then
              "https://${service.host}${service.path}"
            else
              "https://${id}";
          group =
            if entry.group or null != null then
              entry.group
            else if service != null then
              service.group
            else
              cfg.group;
          description =
            if entry.description or null != null then
              entry.description
            else if service != null then
              service.description
            else
              "";
          icon =
            if entry.icon or null != null then
              entry.icon
            else if service != null then
              service.icon
            else
              null;
          registrySettings =
            if service != null && service.widget != null then
              let
                widgetUrl =
                  if service.upstreamHost != null then
                    "http://${service.upstreamHost}.${config.olympia.mesh.baseDomain}:${toString service.port}${service.path}"
                  else
                    "https://${service.host}${service.path}";
              in
              {
                widget = service.widget // {
                  url = widgetUrl;
                };
              }
            else
              { };
        in
        if !enabled then
          null
        else
          {
            inherit group;
            value = {
              ${name} = {
                inherit href description;
              }
              // lib.optionalAttrs (icon != null) {
                inherit icon;
              }
              // lib.recursiveUpdate registrySettings (entry.settings or { });
            };
          };

      entries = lib.filter (entry: entry != null) (map mkEntry entryIds);

      groupedEntries = lib.groupBy (entry: entry.group) entries;
    in
    {
      options.olympia.homepage = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether to enable the Homepage dashboard.";
        };

        host = lib.mkOption {
          type = lib.types.str;
          default = config.olympia.services.homepage.host;
          description = "Public hostname used by Homepage. Defaults to the service registry.";
        };

        title = lib.mkOption {
          type = lib.types.str;
          default = "Homepage";
          description = "Title shown in the Homepage header.";
        };

        group = lib.mkOption {
          type = lib.types.str;
          default = "Services";
          description = "Default group for custom entries not in the service registry.";
        };

        entries = lib.mkOption {
          type = lib.types.attrsOf entryType;
          default = { };
          description = ''
            Overrides for Homepage service entries, keyed by service registry ID.
            Entries are generated from olympia.services. Additional custom entries
            may use an arbitrary key with an explicit href.
          '';
        };

        environmentFiles = lib.mkOption {
          type = lib.types.listOf lib.types.path;
          default = [ ];
          description = ''
            Environment files passed to Homepage. Use this for widget secrets
            referenced as {env}`HOMEPAGE_VAR_*` from the service registry.
          '';
        };
      };

      config = lib.mkMerge [
        (lib.mkIf cfg.enable {
          services.caddy.virtualHosts.${cfg.host}.extraConfig = ''
            reverse_proxy 127.0.0.1:${toString config.services.homepage-dashboard.listenPort}
          '';

          services.homepage-dashboard = {
            enable = true;

            inherit (cfg) environmentFiles;

            allowedHosts = lib.mkDefault "${cfg.host},localhost:${toString config.services.homepage-dashboard.listenPort},127.0.0.1:${toString config.services.homepage-dashboard.listenPort}";

            settings.title = lib.mkDefault cfg.title;

            services = lib.mapAttrsToList (group: groupEntries: {
              ${group} = map (entry: entry.value) groupEntries;
            }) groupedEntries;
          };

          olympia.persistence.directories = [ "/var/lib/private/homepage-dashboard" ];
        })
      ];
    };
}
