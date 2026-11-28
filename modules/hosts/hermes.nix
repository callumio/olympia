{ config, ... }:
let
  modules = config.flake.modules.nixos;

  # NFSv4 paths are relative to the server's fsid=0 root (/srv/nfs on atlas),
  # so the client mounts :/media and :/photos, not the server-side paths.
  nfsMount =
    {
      share,
      options,
    }:
    {
      device = "atlas.net.cleslie.uk:${share}";
      fsType = "nfs4";
      options = [
        "_netdev"
        "nofail"
        "noatime"
        "nosuid"
        "nodev"
        "noexec"
        "x-systemd.automount"
        "x-systemd.requires=tailscaled-autoconnect.service"
      ]
      ++ options;
    };
in
{
  hosts.hermes = {
    system = "x86_64-linux";

    module = { ... }: {
      imports = [
        modules.base
        modules.core
        modules.ssh
        modules.zfs
        modules.impermanent
        modules.tailscale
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

      # atlas exports /media read-only and /photos read-write. Photos is a hard
      # mount because it is writable; media can be soft because a stale read
      # only fails the operation.
      fileSystems = {
        "/media" = nfsMount {
          share = "/media";
          options = [
            "ro"
            "soft"
            "timeo=50"
            "retrans=5"
          ];
        };

        "/photos" = nfsMount {
          share = "/photos";
          options = [
            "rw"
            "hard"
          ];
        };
      };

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
