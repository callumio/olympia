{ config, ... }:
let
  modules = config.flake.modules.nixos;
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
