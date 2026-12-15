{ config, ... }:
let
  modules = config.flake.modules.nixos;

  # NFSv4 paths are relative to the server's fsid=0 root (/srv/nfs on atlas),
  # so the client mounts :/media, not the server-side path. Atlas' LAN address
  # is 192.168.4.44.
  nfsMount =
    {
      share,
      options,
    }:
    {
      device = "192.168.4.44:${share}";
      fsType = "nfs4";
      options = [
        "_netdev"
        "nofail"
        "noatime"
        "nosuid"
        "nodev"
        "noexec"
        "x-systemd.automount"
      ]
      ++ options;
    };
in
{
  hosts.hermes = {
    system = "x86_64-linux";

    module =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        imports = [
          modules.base
          modules.core
          modules.ssh
          modules.zfs
          modules.impermanent
          modules.tailscale
          modules.caddy
          modules.jellyfin
          modules.seerr
          modules.vaultwarden
        ];

        networking.hostId = "7d2a9c41";
        time.timeZone = "Europe/London";

        boot = {
          initrd.availableKernelModules = [
            "xhci_pci"
            "ahci"
            "sd_mod"
          ];

          loader = {
            systemd-boot = {
              enable = true;
              configurationLimit = 5;
            };

            efi.canTouchEfiVariables = true;
          };
        };

        olympia.tailscale = {
          authKeyFile = ../../secrets/tailscale-auth-bootstrap-key.age;
          ssh = true;
        };
        olympia.deploy = {
          enable = true;
          hostname = "hermes.net.cleslie.uk";
          publicKeys = [ ];
          sshOpts = [
            "-o"
            "StrictHostKeyChecking=accept-new"
          ];
        };

        # atlas exports /tank/media at /media read-write. Aurral runs on
        # hermes and needs to write its music library and remove imported
        # slskd downloads, so this uses a hard mount rather than the previous
        # read-only soft mount.
        fileSystems."/media" = nfsMount {
          share = "/media";
          options = [
            "rw"
            "hard"
            "rsize=1048576"
            "wsize=1048576"
            "actimeo=60"
            "nconnect=4"
            "nodiratime"
          ];
        };

        # N100 (Alder Lake-N) iGPU. QSV needs the iHD driver, oneVPL and the
        # OpenCL runtime for tone mapping/subtitle burn-in.
        hardware = {
          enableRedistributableFirmware = true;

          graphics = {
            enable = true;
            extraPackages = with pkgs; [
              intel-media-driver
              intel-compute-runtime
              vpl-gpu-rt
            ];
          };
        };

        services.jellyfin = {
          forceEncodingConfig = false; # false until enableVppToneMapping = true; support in nixos

          hardwareAcceleration = {
            enable = true;
            type = "qsv";
            device = "/dev/dri/renderD128";
          };

          transcoding = {
            enableHardwareEncoding = true;
            deleteSegments = true;
            enableIntelLowPowerEncoding = true;
            throttleTranscoding = true;
            enableToneMapping = true;
            hardwareDecodingCodecs = {
              av1 = true;
              vc1 = true;
              vp8 = true;
              vp9 = true;
              h264 = true;
              hevc = true;
              mpeg2 = true;
              hevc10bit = true;
              hevcRExt10bit = true;
              hevcRExt12bit = true;
            };
            hardwareEncodingCodecs.hevc = true;
          };
        };

        # systemd's PrivateUsers=self does not map supplementary groups, so the
        # jellyfin user would lose access to /dev/dri/renderD128 even with the
        # render group. "identity" maps the first 65536 UIDs/GIDs 1:1 and keeps
        # the capability isolation.
        systemd.services.jellyfin = {
          environment.LIBVA_DRIVER_NAME = "iHD";
          serviceConfig.PrivateUsers = lib.mkForce "identity";
        };

        users.users.jellyfin.extraGroups = [
          "video"
          "render"
        ];

        services.slimserver = {
          enable = true;

          # Lyrion has no base-path setting and always generates root-relative
          # links. Adding a "slim" skin (aliasing Default) makes it use /slim/
          # as the webroot when reached through Caddy, so assets keep working.
          package = pkgs.slimserver.overrideAttrs (old: {
            postFixup = (old.postFixup or "") + ''
              ln -s Default $out/HTML/slim
            '';
          });
        };
        networking.firewall = {
          allowedTCPPorts = [
            3483 # slimproto
            9000 # Webui
            9090
          ];
          allowedUDPPorts = [ 3483 ]; # slimproto discovery
        };

        # Aurral writes its library straight into atlas' /media/library/music.
        # slskd stays on atlas and is reached over the tailnet.
        services.aurral = {
          enable = true;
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
            LIBRARY_FOLDER = "/media/library/music";
            FILE_BROWSE_ROOTS = "/media/library/music";
            TRUST_PROXY = "true";
          };

          directories = [ "/media/slskd/downloading" ];
        };

        # The library is managed by atlas; do not try to chown the NFS mount
        # from hermes.
        systemd.tmpfiles.settings."10-aurral" = lib.mkForce { };

        systemd.services.aurral = {
          unitConfig.RequiresMountsFor = [ "/media" ];

          # Keep library files readable through NFS.
          serviceConfig.UMask = lib.mkForce "0022";
        };

        networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 3001 ];

        services.caddy.virtualHosts."watch.cleslie.uk".extraConfig = ''
          reverse_proxy 127.0.0.1:8096 {
            flush_interval -1
          }
        '';

        services.caddy.virtualHosts."music.cleslie.uk".extraConfig = ''
          reverse_proxy 127.0.0.1:3001
        '';

        environment.persistence.${config.olympia.persistencePath}.directories = [
          "/var/lib/caddy"
          "/var/lib/aurral"
          "/var/lib/slimserver"
        ];

        olympia.seerr.host = "request.cleslie.uk";
        olympia.vaultwarden.host = "vaultwarden.cleslie.uk";

        olympia.admins.admin = {
          description = "Admin user";
          extraGroups = [ "wheel" ];
          opensshKeys = [
            "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHW89GwFXo01iKQKY6NVRTN61/1SIoYhN3sAo18hLY17 ssh@cleslie.uk"
          ];
          passwordFile = ../../secrets/hermes-admin-pw.age;
        };

        olympia.storage = {
          disks.boot = {
            device = "/dev/disk/by-id/wwn-0x5000000123456789";
            efi = true;
          };

          pools.rpool = {
            mode = "single";
            members = [ "boot" ];
            profile = "impermanent";
          };
        };
      };
  };
}
