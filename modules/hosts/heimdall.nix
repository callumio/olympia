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
        mediaApps = {
          sonarr = 8989;
          radarr = 7878;
          prowlarr = 9696;
          bazarr = 6767;
          qui = 5252;
          slskd = 5030;
        };

        mediaRoutes = lib.concatStringsSep "\n" (
          lib.mapAttrsToList (name: port: ''
            @${name} path /${name} /${name}/*
            handle @${name} {
              reverse_proxy atlas.net.cleslie.uk:${toString port} {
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
        time.timeZone = "Europe/London";

        # Caddy's ACME account and certificates; otherwise every boot obtains
        # new certificates.
        environment.persistence.${config.olympia.persistencePath}.directories = [
          "/var/lib/caddy"
        ];

        environment.systemPackages = with pkgs; [
          hello
        ];

        olympia.headscale.hetm = {
          audience = "hetm.cleslie.uk";
          host = "hetm.cleslie.uk";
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
          host = "homepage.cleslie.uk";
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
        services.caddy.virtualHosts."media.cleslie.uk".extraConfig = ''
          basic_auth {
            admin {$MEDIA_BASIC_AUTH_HASH}
          }

          ${mediaRoutes}

          @slim path /slim /slim/*
          handle @slim {
            reverse_proxy hermes.net.cleslie.uk:9000 {
              transport http {
                resolvers 100.100.100.100
              }
            }
          }

          handle {
            respond "Not found" 404
          }
        '';

        olympia.zeroclaw = {
          enable = true;
          telegram.allowedUsers = [ "7949736921" ];
        };

        olympia.admins.admin = {
          description = "Admin user";
          extraGroups = [ "wheel" ];
          opensshKeys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHW89GwFXo01iKQKY6NVRTN61/1SIoYhN3sAo18hLY17 ssh@cleslie.uk"
          ];
          passwordFile = ../../secrets/heimdall-admin-pw.age;
        };

        olympia.deploy = {
          enable = true;
          hostname = "heimdall.net.cleslie.uk";
          publicKeys = [ ];
          sshOpts = [
            "-o"
            "StrictHostKeyChecking=accept-new"
          ];
        };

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
