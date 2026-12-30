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
        pkgs,
        ...
      }:
      let
        mediaServices = lib.filterAttrs (
          _: svc: svc.host != null && svc.path != "" && svc.upstreamHost != null
        ) config.olympia.services;

        mediaHosts = lib.unique (map (svc: svc.host) (lib.attrValues mediaServices));
        mediaHost = lib.head mediaHosts;
        pocketId = config.olympia.services.pocketid;

        mediaIndex = pkgs.writeTextDir "index.html" ''
          <!doctype html>
          <html lang="en">
            <head>
              <meta charset="utf-8">
              <title>Media Management</title>
            </head>
            <body>
              <h1>Media Management</h1>
              <ul>
                ${lib.concatStringsSep "\n" (
                  lib.mapAttrsToList (_: svc: ''
                    <li><a href="${lib.escapeXML svc.path}">${lib.escapeXML svc.name}</a> - ${lib.escapeXML svc.description}</li>
                  '') (lib.filterAttrs (_: svc: svc.host == mediaHost) mediaServices)
                )}
              </ul>
            </body>
          </html>
        '';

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
          modules.pocket-id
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

        age.secrets.media-oidc-env = {
          file = ../../secrets/media-oidc-env.age;
          mode = "0400";
        };

        systemd.services.caddy.after = [ "pocket-id.service" ];

        services.caddy = {
          package = pkgs.caddy.withPlugins {
            plugins = [ "github.com/greenpau/caddy-security@v1.8.1" ];
            hash = "sha256-QHdh2irVZNAHvbKRkO5UCv1DbTvyNoxb3xDAacB91D8=";
          };

          environmentFile = config.age.secrets.media-oidc-env.path;

          # Register the Pocket ID OIDC client with this callback URL:
          # https://${mediaHost}/_authcrunch/oauth2/media_admin/authorization-code-callback
          # and restrict access to the media_admin group in Pocket ID.
          globalConfig = ''
            security {
              oauth identity provider pocketid {
                realm pocketid
                driver generic
                client_id {env.POCKET_ID_CLIENT_ID}
                client_secret {env.POCKET_ID_CLIENT_SECRET}
                scopes openid email profile groups
                base_auth_url https://${pocketId.host}
                metadata_url http://${pocketId.host}/.well-known/openid-configuration
                extract groups from userinfo
                delay_start 3
              }

              authorization policy media_admin {
                use oauth identity provider pocketid
                oauth public origin https://${mediaHost}
                oauth session lifetime 28800
                allow roles media_admin
              }
            }
          '';

          # The media management UIs live on atlas' tailnet address. Heimdall is
          # their only public entry point, protected by Pocket ID sign-in and
          # limited to the media_admin group, while APIs continue to use the
          # tailnet ports directly. Hosts, paths, and ports come from the shared
          # service registry.
          virtualHosts = lib.genAttrs mediaHosts (host: {
            extraConfig = ''
              route {
                authorize with media_admin
                ${mediaRoutesFor host}
                handle / {
                  root * ${mediaIndex}
                  rewrite * /index.html
                  file_server
                }
                handle {
                  respond "Not found" 404
                }
              }
            '';
          });
        };

        assertions = [
          {
            assertion = builtins.length mediaHosts == 1;
            message = "heimdall's media Caddy authorization expects exactly one media host in olympia.services.";
          }
        ];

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
