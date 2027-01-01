{ config, ... }:
let
  modules = config.flake.modules.nixos;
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
      let
        # NFSv4 paths are relative to the server's fsid=0 root, so the client
        # mounts the export name rather than the server-side filesystem path.
        nfsMount =
          {
            share,
            options,
          }:
          {
            device = "${config.olympia.lan.atlasAddress}:${share}";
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
        imports = [
          modules.base
          modules.core
          modules.ssh
          modules.admin-user
          modules.zfs
          modules.impermanent
          modules.tailscale
          modules.caddy
          modules.aurral
          modules.jellyfin
          modules.seerr
          modules.vaultwarden
          modules.immich
        ];

        networking.hostId = "7d2a9c41";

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
        olympia.deploy.enable = true;

        # atlas exports the media tree read-write. Aurral runs on hermes and
        # needs to write its music library and remove imported slskd downloads,
        # so this uses a hard mount rather than a read-only soft mount.
        fileSystems.${config.olympia.storage.mediaMount} = nfsMount {
          share = "/${config.olympia.storage.nfsMediaExport}";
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

        fileSystems.${config.olympia.storage.photosMount} = nfsMount {
          share = "/${config.olympia.storage.nfsPhotosExport}";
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

        services.slimserver.enable = true;

        # Slimserver is LAN-only. The host firewall uses the iptables backend,
        # so accept its ports only from the LAN CIDR instead of all interfaces.
        networking.firewall.extraCommands = ''
          iptables -w -A nixos-fw -s ${config.olympia.lan.cidr} -p tcp --dport ${toString config.olympia.ports.slimserverSlimproto} -j nixos-fw-accept
          iptables -w -A nixos-fw -s ${config.olympia.lan.cidr} -p tcp --dport ${toString config.olympia.ports.slimserver} -j nixos-fw-accept
          iptables -w -A nixos-fw -s ${config.olympia.lan.cidr} -p tcp --dport ${toString config.olympia.ports.slimserverCli} -j nixos-fw-accept
          iptables -w -A nixos-fw -s ${config.olympia.lan.cidr} -p udp --dport ${toString config.olympia.ports.slimserverSlimproto} -j nixos-fw-accept
        '';

        olympia.persistence.directories = [ "/var/lib/slimserver" ];

        olympia.admins.admin.passwordFile = ../../secrets/hermes-admin-pw.age;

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
