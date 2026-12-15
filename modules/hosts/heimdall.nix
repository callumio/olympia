{ config, ... }:
let
  modules = config.flake.modules.nixos;
in
{
  hosts.heimdall = {
    system = "aarch64-linux";

    module =
      {
        config,
        lib,
        ...
      }:
      let
        mediaApps = {
          sonarr = config.olympia.ports.sonarr;
          radarr = config.olympia.ports.radarr;
          prowlarr = config.olympia.ports.prowlarr;
          bazarr = config.olympia.ports.bazarr;
          qui = config.olympia.ports.qui;
          slskd = config.olympia.ports.slskd;
        };

        mediaRoutes = lib.concatStringsSep "\n" (
          lib.mapAttrsToList (name: port: ''
            @${name} path /${name} /${name}/*
            handle @${name} {
              reverse_proxy atlas.${config.olympia.mesh.baseDomain}:${toString port} {
                header_up -Authorization
                transport http {
                  resolvers 100.100.100.100
                }
              }
            }
          '') mediaApps
        );
      in
      {
        imports = [
          modules.base
          modules.core
          modules.ssh
          modules.admin-user
          modules.oracle-ampere
          modules.headscale
          modules.tailscale
          modules.caddy
          modules.homepage
          modules.zeroclaw
          modules.zfs
          modules.impermanent
        ];

        networking.hostId = "1206fe36";

        olympia.headscale.hetm = {
          audience = "hetm.${config.olympia.mesh.publicDomain}";
          host = "hetm.${config.olympia.mesh.publicDomain}";
          allow = [
            "repo:callumio@16057677/olympia@1456726824:ref:refs/heads/main"
          ];
        };

        olympia.tailscale = {
          authKeyFile = ../../secrets/tailscale-auth-bootstrap-key.age;
          acceptDns = false;
          ssh = true;
        };

        olympia.homepage = {
          enable = true;
          host = "home.${config.olympia.mesh.publicDomain}";
          title = "Olympia";
        };

        age.secrets.media-basic-auth = {
          file = ../../secrets/media-basic-auth.age;
          mode = "0400";
        };

        services.caddy.environmentFile = config.age.secrets.media-basic-auth.path;

        # The media management UIs live on atlas' tailnet address. Heimdall is
        # their only public entry point, protected by basic auth, while APIs
        # continue to use the tailnet ports directly.
        services.caddy.virtualHosts."media.${config.olympia.mesh.publicDomain}".extraConfig = ''
          basic_auth {
            admin {$MEDIA_BASIC_AUTH_HASH}
          }

          ${mediaRoutes}

          handle {
            respond "Not found" 404
          }
        '';

        olympia.zeroclaw = {
          enable = true;
          telegram.allowedUsers = [ "7949736921" ];
        };

        olympia.admins.admin.passwordFile = ../../secrets/heimdall-admin-pw.age;

        olympia.deploy.enable = true;

        olympia.storage = {
          disks.main = {
            device = "/dev/disk/by-id/wwn-0x602da4941f76473ab6648d624166ebf8";
            efi = true;
          };

          pools.rpool = {
            mode = "single";
            members = [ "main" ];
            profile = "impermanent";
          };
        };
      };
  };
}
