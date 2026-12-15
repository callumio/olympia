{
  config,
  inputs,
  ...
}:
let
  caddyModule = config.flake.modules.nixos.caddy;
in
{
  flake.modules.nixos.headscale =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      cfg = config.olympia.headscale;
      ports = config.olympia.ports;

      serverPort = port: "tag:server:${toString port}";

      mediaPorts = map (name: toString ports.${name}) [
        "bazarr"
        "qui"
        "radarr"
        "jellyfin"
        "sonarr"
        "prowlarr"
        "slskd"
        "slimserver"
      ];

      # Ownerless tags are intentional. Headscale only requires the tag key to
      # exist; membership is granted by a tagged pre-auth key or `headscale
      # nodes tag`. Keeping owners empty means no user can self-assign these tags.
      policy = {
        tagOwners = {
          "tag:ci" = [ ];
          "tag:server" = [ ];
        };

        acls = [
          # Interactive admin access to the whole tailnet.
          {
            action = "accept";
            src = [ "autogroup:member" ];
            dst = [ "*:*" ];
          }

          # Cross-server NFS.
          {
            action = "accept";
            src = [ "tag:server" ];
            dst = [ (serverPort ports.nfs) ];
          }

          # Media services: Jellyfin, Radarr and Sonarr APIs, the management UIs
          # proxied by Caddy on heimdall, and slskd on atlas (reached by Aurral).
          {
            action = "accept";
            src = [ "tag:server" ];
            dst = [ (serverPort (lib.concatStringsSep "," mediaPorts)) ];
          }

          # Aurral web UI/API, exposed on the tailnet from hermes.
          {
            action = "accept";
            src = [ "tag:server" ];
            dst = [ (serverPort ports.aurral) ];
          }

          # CI may only reach deploy targets over SSH.
          {
            action = "accept";
            src = [ "tag:ci" ];
            dst = [ (serverPort ports.ssh) ];
          }
        ];

        # Tailscale SSH rules are separate from packet ACLs. Without an `ssh`
        # rule, tailscaled denies keyless SSH even when port 22 is allowed above.
        ssh = [
          {
            action = "accept";
            src = [ "tag:ci" ];
            dst = [ "tag:server" ];
            users = [ "deploy" ];
          }
          {
            action = "accept";
            src = [ "autogroup:member" ];
            dst = [ "tag:server" ];
            users = [
              "root"
              "deploy"
            ];
          }
        ];
      };

      policyFile = pkgs.writeText "headscale-policy.hujson" (builtins.toJSON policy);
    in
    {
      imports = [
        caddyModule
        inputs.forge.nixosModules.hetm
      ];

      options.olympia.headscale = {
        host = lib.mkOption {
          type = lib.types.str;
          default = config.olympia.mesh.headscaleHost;
          description = "Public hostname used by Headscale.";
        };

        baseDomain = lib.mkOption {
          type = lib.types.str;
          default = config.olympia.mesh.baseDomain;
          description = "MagicDNS base domain.";
        };

        hetm = {
          enable = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Enable the Headscale pre-authentication key minter.";
          };

          audience = lib.mkOption {
            type = lib.types.str;
            description = "OIDC audience for hetm.";
          };

          host = lib.mkOption {
            type = lib.types.str;
            description = "Public hostname used by hetm.";
          };

          allow = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "Allowed OIDC subject patterns.";
          };
        };
      };

      config = lib.mkMerge [
        {
          environment.etc."headscale/policy.hujson".source = policyFile;

          services.headscale = {
            enable = true;
            address = "127.0.0.1";
            port = 8080;

            settings = {
              server_url = "https://${cfg.host}";

              policy = {
                mode = "file";
                path = "/etc/headscale/policy.hujson";
              };

              prefixes = {
                v4 = config.olympia.mesh.tailnetCidr;
              };

              dns = {
                magic_dns = true;
                base_domain = cfg.baseDomain;
                override_local_dns = true;

                # DoH URLs are resolved by tailscaled itself (Cloudflare and
                # Quad9 are well-known, so no bootstrap lookup is needed), which
                # keeps MagicDNS working while avoiding plaintext port 53.
                nameservers.global = [
                  "https://cloudflare-dns.com/dns-query"
                  "https://dns.quad9.net/dns-query"
                ];
              };
              unix_socket_permission = "0770";
            };
          };

          systemd.services.headscale = {
            serviceConfig.ExecReload = "${pkgs.coreutils}/bin/kill -HUP $MAINPID";
            reloadTriggers = [ policyFile ];
          };

          services.hetm = {
            enable = cfg.hetm.enable;

            inherit (cfg.hetm) audience allow;
          };

          services.caddy.virtualHosts = {
            "${cfg.host}".extraConfig = ''
              reverse_proxy ${config.services.headscale.address}:${toString config.services.headscale.port}
            '';
          }
          // lib.optionalAttrs cfg.hetm.enable {
            "${cfg.hetm.host}".extraConfig = ''
              reverse_proxy ${config.services.hetm.address}:${toString config.services.hetm.port}
            '';
          };
        }
        (lib.optionalAttrs (options.environment ? persistence) {
          environment.persistence.${config.olympia.persistencePath}.directories = [
            "/var/lib/headscale"
          ];
        })
        (lib.optionalAttrs (options ? olympia.homepage) {
          olympia.homepage.entries = {
            ${cfg.host}.enable = false;
            ${cfg.hetm.host}.enable = false;
          };
        })
      ];
    };

  flake.modules.nixos.tailscale =
    {
      config,
      lib,
      options,
      ...
    }:
    let
      cfg = config.olympia.tailscale;
    in
    {
      options.olympia.tailscale = {
        authKeyFile = lib.mkOption {
          type = lib.types.nullOr lib.types.path;
          default = null;
          description = "Optional file containing a pre-authentication key.";
        };

        loginServer = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = "https://${config.olympia.mesh.headscaleHost}";
          description = "Coordination server URL. Defaults to the shared Headscale host; set to null to use Tailscale's hosted service.";
        };

        acceptDns = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Whether Tailscale should accept DNS settings from the coordination server.";
        };

        ssh = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Whether Tailscale SSH should serve SSH on the tailnet address.
            This only takes effect when {option}`authKeyFile` is set, because
            NixOS only applies `extraUpFlags` during auth-key login.
          '';
        };
      };

      config = lib.mkMerge [
        {
          assertions = lib.optional cfg.ssh {
            assertion = cfg.authKeyFile != null;
            message = "olympia.tailscale.ssh requires olympia.tailscale.authKeyFile, because NixOS only applies extraUpFlags during auth-key login.";
          };

          age.secrets.tailscale-auth-key = lib.mkIf (cfg.authKeyFile != null) {
            file = cfg.authKeyFile;
          };

          services.tailscale = {
            enable = true;
            openFirewall = true;

            authKeyFile = lib.mkIf (cfg.authKeyFile != null) config.age.secrets.tailscale-auth-key.path;

            extraUpFlags =
              lib.optional (cfg.loginServer != null) "--login-server=${cfg.loginServer}"
              ++ lib.optional cfg.ssh "--ssh";

            # accept-dns is a persisted preference rather than a login flag, so
            # reconcile it on every boot; extraUpFlags only run at first auth.
            extraSetFlags = [ "--accept-dns=${lib.boolToString cfg.acceptDns}" ];
          };
        }
        (lib.optionalAttrs (options.environment ? persistence) {
          environment.persistence.${config.olympia.persistencePath}.directories = [
            "/var/lib/tailscale"
          ];
        })
      ];
    };
}
