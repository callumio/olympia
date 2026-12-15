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
        mediaServices = lib.filterAttrs (
          _: svc: svc.host != null && svc.path != "" && svc.upstreamHost != null
        ) config.olympia.services;

        mediaHosts = lib.unique (map (svc: svc.host) (lib.attrValues mediaServices));

        mediaRoutesFor =
          host:
          lib.concatStringsSep "\n" (
            lib.mapAttrsToList (name: svc: ''
              @${name} path ${svc.path} ${svc.path}/*
              handle @${name} {
                reverse_proxy ${svc.upstreamHost}.${config.olympia.mesh.baseDomain}:${toString svc.port} {
                  header_up -Authorization
                }
              }
            '') (lib.filterAttrs (_: svc: svc.host == host) mediaServices)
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
          modules.zfs
          modules.impermanent
        ];

        networking.hostId = "1206fe36";

        olympia.headscale.hetm = {
          allow = [
            "repo:callumio@16057677/olympia@1456726824:ref:refs/heads/main"
          ];
        };

        olympia.tailscale = {
          authKeyFile = ../../secrets/tailscale-auth-bootstrap-key.age;
          ssh = true;
        };

        olympia.homepage = {
          enable = true;
          title = "Olympia";
        };

        age.secrets.homepage-env = {
          file = ../../secrets/homepage-env.age;
          mode = "0400";
        };

        olympia.homepage.environmentFiles = [ config.age.secrets.homepage-env.path ];

        age.secrets.media-basic-auth = {
          file = ../../secrets/media-basic-auth.age;
          mode = "0400";
        };

        services.caddy.environmentFile = config.age.secrets.media-basic-auth.path;

        # The media management UIs live on atlas' tailnet address. Heimdall is
        # their only public entry point, protected by basic auth, while APIs
        # continue to use the tailnet ports directly. Hosts, paths, and ports
        # come from the shared service registry.
        services.caddy.virtualHosts = lib.genAttrs mediaHosts (host: {
          extraConfig = ''
            basic_auth {
              admin {$MEDIA_BASIC_AUTH_HASH}
            }

            ${mediaRoutesFor host}

            handle {
              respond "Not found" 404
            }
          '';
        });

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
