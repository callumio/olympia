_:

{
  flake.modules.nixos.nfs =
    { config, lib, ... }:
    let
      cfg = config.olympia.nfs;
    in
    {
      options.olympia.nfs = {
        squashUid = lib.mkOption {
          type = lib.types.int;
          default = 1000;
          description = "UID that NFS clients are squashed to.";
        };

        squashGid = lib.mkOption {
          type = lib.types.int;
          default = 169;
          description = "GID that NFS clients are squashed to.";
        };
      };

      config = {
        # NFSv4 pseudo-root. The client sees /media; the bind mount keeps the
        # public export tree separate from /tank/backup.
        # /media is the tank/media root, so /media/library holds the library and
        # /media/slskd holds slskd's downloads for Aurral on hermes. qBittorrent's
        # download area is also under /media, but hermes only accesses it when
        # explicitly configured.
        fileSystems."/srv/nfs/media" = {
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

          # Hermes writes as the atlas media group (169) so Aurral can manage the
          # library and clean up slskd's downloads. Exposed both on the tailnet
          # and over the LAN, where atlas is 192.168.4.44.
          exports = {
            "/srv/nfs" = {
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

            "/srv/nfs/media" = {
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
