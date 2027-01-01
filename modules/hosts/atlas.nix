{ config, ... }:
let
  modules = config.flake.modules.nixos;
in
{
  hosts.atlas = {
    system = "x86_64-linux";

    module = { config, lib, ... }: {
      imports = [
        modules.base
        modules.core
        modules.ssh
        modules.admin-user
        modules.tailscale
        modules.nixarr
        modules.beets
        modules.nfs
        modules.zfs
        modules.impermanent
      ];

      networking.hostId = "3b879400";

      boot.loader.grub = {
        enable = true;
        efiSupport = false;
        configurationLimit = 5;
      };

      boot.zfs.extraPools = [ "tank" ];

      olympia.tailscale = {
        authKeyFile = ../../secrets/tailscale-auth-bootstrap-key.age;
        ssh = true;
      };

      # slskd runs alongside the media library; Aurral on hermes connects to
      # its API over the tailnet and shares the same paths through NFS.
      age.secrets.slskd-env = {
        file = ../../secrets/slskd-env.age;
        mode = "0400";
      };

      services.slskd = {
        enable = true;
        group = "media";
        environmentFile = config.age.secrets.slskd-env.path;

        settings = {
          web = {
            # Firewall keeps this on the tailnet; hermes is the only client.
            ip_address = "0.0.0.0";
            port = config.olympia.services.slskd.port;
            url_base = "/slskd";
            https.disabled = true;

            # Aurral connects without an API key over the tailnet.
            authentication.disabled = true;
          };

          directories = {
            downloads = "${config.olympia.storage.mediaMount}/slskd/downloading";
            incomplete = "${config.olympia.storage.mediaMount}/slskd/incomplete";
          };

          shares.directories = [ "${config.olympia.storage.mediaMount}/library/music" ];
          remote_file_management = true;

          soulseek.listen_port = 50300;
        };
      };

      # Expose the media dataset at the shared mount path on atlas too, so
      # slskd reports the same paths that hermes sees through the NFS mount.
      fileSystems.${config.olympia.storage.mediaMount} = {
        device = config.olympia.storage.mediaPath;
        fsType = "none";
        options = [
          "bind"
          "nofail"
        ];
        depends = [ config.olympia.storage.mediaPath ];
      };

      systemd.services.slskd.unitConfig.RequiresMountsFor = [
        config.olympia.storage.mediaPath
        config.olympia.storage.mediaMount
      ];

      # The upstream module builds a nested list for ReadOnlyPaths, which
      # systemd cannot render.
      systemd.services.slskd.serviceConfig.ReadOnlyPaths = lib.mkForce [
        "${config.olympia.storage.mediaMount}/library/music"
      ];

      # slskd's default umask creates 0755 album folders, so the media group
      # cannot delete imported files over NFS. Make new files group-writable;
      # hermes is squashed to gid 169 by the export.
      systemd.services.slskd.serviceConfig.UMask = "0002";

      networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
        config.olympia.services.slskd.port
      ];

      olympia.persistence.directories = [ "/var/lib/slskd" ];

      olympia.admins.admin.passwordFile = ../../secrets/atlas-admin-pw.age;

      olympia.deploy.enable = true;

      olympia.storage = {
        disks = {
          boot = {
            device = "/dev/disk/by-id/ata-Samsung_SSD_840_EVO_120GB_S1D5NSAF662893M";
            efi = true;
            biosBoot = true;
          };

          data1.device = "/dev/disk/by-id/wwn-0x5000cca2677638a4";
          data2.device = "/dev/disk/by-id/wwn-0x5000cca26776f204";
          data3.device = "/dev/disk/by-id/wwn-0x5000cca26776f660";
          data4.device = "/dev/disk/by-id/wwn-0x5000cca26776f8e8";
        };

        pools = {
          rpool = {
            mode = "single";
            members = [ "boot" ];
            profile = "impermanent";
          };

          tank = {
            mode = "raidz2";
            members = [
              "data1"
              "data2"
              "data3"
              "data4"
            ];
            profile = "none";

            datasets = {
              media = {
                mountpoint = config.olympia.storage.mediaPath;
                options = {
                  recordsize = "1M";
                  compression = "lz4";
                  xattr = "sa";
                  acltype = "posixacl";
                  snapdir = "hidden";
                };
              };

              photos = {
                mountpoint = config.olympia.storage.photosPath;
                options = {
                  recordsize = "1M";
                  compression = "lz4";
                  xattr = "sa";
                  acltype = "posixacl";
                  snapdir = "hidden";
                };
              };

              backup = {
                mountpoint = "/tank/backup";
                options = {
                  recordsize = "1M";
                  compression = "zstd";
                };
              };
            };
          };
        };
      };
    };
  };
}
