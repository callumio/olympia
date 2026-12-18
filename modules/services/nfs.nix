_:

{
  flake.modules.nixos.nfs =
    { config, lib, ... }:
    let
      cfg = config.olympia.nfs;
      exportRoot = config.olympia.storage.nfsExportRoot;
      mediaExportPath = "${exportRoot}/${config.olympia.storage.nfsMediaExport}";
    in
    {
      options.olympia.nfs = {
        squashUid = lib.mkOption {
          type = lib.types.int;
          default = config.users.users.admin.uid;
          description = "UID that NFS clients are squashed to. Defaults to the admin user's UID.";
        };

        squashGid = lib.mkOption {
          type = lib.types.int;
          default = config.users.groups.media.gid;
          description = "GID that NFS clients are squashed to. Defaults to the media group's GID.";
        };
      };

      config = {
        # NFSv4 pseudo-root and its media child. The bind mount keeps the public
        # export tree separate from the backup dataset.
        fileSystems.${mediaExportPath} = {
          device = config.olympia.storage.mediaPath;
          fsType = "none";
          options = [
            "bind"
            "nofail"
          ];
          depends = [ config.olympia.storage.mediaPath ];
        };

        services.nfs.server = {
          enable = true;
          createMountPoints = true;

          # Clients write as the media group so Aurral can manage its staging
          # folder and clean up slskd's downloads. Exposed on both the tailnet
          # and LAN.
          exports = {
            ${exportRoot} = {
              "${config.olympia.mesh.tailnetCidr}" = [
                "ro"
                "fsid=0"
                "crossmnt"
                "no_subtree_check"
              ];
              "${config.olympia.lan.cidr}" = [
                "ro"
                "fsid=0"
                "crossmnt"
                "no_subtree_check"
              ];
            };

            ${mediaExportPath} = {
              "${config.olympia.mesh.tailnetCidr}" = [
                "rw"
                "nohide"
                "no_subtree_check"
                "all_squash"
                "anonuid=${toString cfg.squashUid}"
                "anongid=${toString cfg.squashGid}"
              ];
              "${config.olympia.lan.cidr}" = [
                "rw"
                "nohide"
                "no_subtree_check"
                "all_squash"
                "anonuid=${toString cfg.squashUid}"
                "anongid=${toString cfg.squashGid}"
              ];
            };
          };
        };

        networking.firewall.interfaces."tailscale0".allowedTCPPorts = [
          config.olympia.ports.nfs
        ];

        # The host uses the iptables firewall backend, where the nftables-only
        # extraInputRules option is ignored. Use iptables rather than ip46tables
        # because the rule is IPv4-only.
        networking.firewall.extraCommands = ''
          iptables -w -A nixos-fw -s ${config.olympia.lan.cidr} -p tcp --dport ${toString config.olympia.ports.nfs} -j nixos-fw-accept
        '';
      };
    };
}
