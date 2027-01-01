_:

{
  flake.modules.nixos.storage-options = { lib, ... }: {
    options.olympia.storage = {
      mediaPath = lib.mkOption {
        type = lib.types.str;
        default = "/tank/media";
        description = "Mount point of the shared media dataset on the NFS server.";
      };

      mediaMount = lib.mkOption {
        type = lib.types.str;
        default = "/media";
        description = "Mount point used to access the shared media tree.";
      };

      nfsExportRoot = lib.mkOption {
        type = lib.types.str;
        default = "/srv/nfs";
        description = "NFSv4 pseudo-root exported by the media server.";
      };

      nfsMediaExport = lib.mkOption {
        type = lib.types.str;
        default = "media";
        description = "Name of the media export below the NFSv4 pseudo-root.";
      };

      photosPath = lib.mkOption {
        type = lib.types.str;
        default = "/tank/photos";
        description = "Mount point of the photos dataset on the NFS server.";
      };

      photosMount = lib.mkOption {
        type = lib.types.str;
        default = "/tank/photos";
        description = "Mount point used to access the shared photos tree.";
      };

      nfsPhotosExport = lib.mkOption {
        type = lib.types.str;
        default = "photos";
        description = "Name of the photos export below the NFSv4 pseudo-root.";
      };

      photosUid = lib.mkOption {
        type = lib.types.int;
        default = 987;
        description = "UID that owns the photos dataset and runs Immich.";
      };

      photosGid = lib.mkOption {
        type = lib.types.int;
        default = 987;
        description = "GID that owns the photos dataset and runs Immich.";
      };

      disks = lib.mkOption {
        default = { };
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              device = lib.mkOption {
                type = lib.types.strMatching "^/dev/disk/by-id/.+";
              };

              efi = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Create a FAT32 boot partition for /boot.";
              };

              biosBoot = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Create a BIOS boot partition for GRUB on legacy BIOS systems.";
              };
            };
          }
        );
      };

      pools = lib.mkOption {
        default = { };
        type = lib.types.attrsOf (
          lib.types.submodule {
            options = {
              mode = lib.mkOption {
                type = lib.types.enum [
                  "single"
                  "raidz1"
                  "raidz2"
                ];
              };

              members = lib.mkOption {
                type = lib.types.listOf lib.types.str;
              };

              profile = lib.mkOption {
                type = lib.types.enum [
                  "impermanent"
                  "none"
                ];
                default = "none";
              };

              datasets = lib.mkOption {
                default = { };
                description = "Extra ZFS datasets for this pool.";
                type = lib.types.attrsOf (
                  lib.types.submodule {
                    options = {
                      mountpoint = lib.mkOption {
                        type = lib.types.nullOr lib.types.str;
                        default = null;
                        description = "Path to mount the dataset to. Null creates the dataset without a mount point.";
                      };

                      options = lib.mkOption {
                        type = lib.types.attrsOf lib.types.str;
                        default = { };
                        description = "ZFS dataset properties, for example recordsize or compression.";
                      };

                      mountOptions = lib.mkOption {
                        type = lib.types.listOf lib.types.str;
                        default = [ "nofail" ];
                        description = "Additional mount options for the generated fileSystems entry. Defaults to nofail so a missing data dataset does not prevent boot.";
                      };
                    };
                  }
                );
              };
            };
          }
        );
      };
    };
  };
}
