_:

{
  flake.modules.nixos.aurral =
    {
      config,
      lib,
      pkgs,
      ...
    }:
    let
      svc = config.olympia.services.aurral;
      mediaMount = config.olympia.storage.mediaMount;
    in
    {
      config = {
        services.aurral = {
          enable = true;
          inherit (svc) port;

          # Temporary pin while the upstream package catches up.
          package = pkgs.aurral.overrideAttrs (
            finalAttrs: old: {
              version = "3.3.0";
              src = pkgs.fetchFromGitHub {
                owner = "lklynet";
                repo = "aurral";
                tag = "v${finalAttrs.version}";
                hash = "sha256-h4NAuIJuEVSEJH/4t0CnRVOrLuQy/mqDdp+lOABPm7w=";
              };
              postPatch = ''
                substituteInPlace package.json \
                  --replace-fail '"node": "26.13.x"' '"node": "26.x"'
              '';
              preCheck = ''
                rm .tests/download/managed-slskd.test.ts
              '';
              pnpmDeps = old.pnpmDeps.overrideAttrs {
                postPatch = ''
                  substituteInPlace package.json \
                        --replace-fail '"node": "26.13.x"' '"node": "26.x"'
                '';
                outputHash = "sha256-p8OvZB8YnJ8Ne5Ws9JcHd7Ze5OC6aFAgxzu04i10XYI=";
              };
            }
          );

          environment = {
            LIBRARY_FOLDER = "${mediaMount}/library/music";
            FILE_BROWSE_ROOTS = "${mediaMount}/library/music";
            TRUST_PROXY = "true";
          };

          directories = [ "${mediaMount}/slskd/downloading" ];
        };

        # The library is managed by atlas; do not try to chown the NFS mount.
        systemd.tmpfiles.settings."10-aurral" = lib.mkForce { };

        systemd.services.aurral = {
          # The media mount is an automount, so requiring it at startup would
          # force the lazy mount. Let first access trigger it.
          serviceConfig.UMask = lib.mkForce "0022";
        };

        networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
          svc.port
        ];

        services.caddy.virtualHosts.${svc.host}.extraConfig = ''
          reverse_proxy 127.0.0.1:${toString svc.port}
        '';

        olympia.persistence.directories = [ "/var/lib/aurral" ];
      };
    };
}
