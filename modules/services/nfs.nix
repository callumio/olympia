_:

{
  flake.modules.nixos.nfs = _: {
    # NFSv4 pseudo-root. The client sees /media; the bind mount keeps the
    # public export tree separate from /tank/backup.
    # /media is the library. qBittorrent's download area stays local to
    # atlas, while slskd downloads live under /media/downloads for Aurral on
    # hermes.
    fileSystems."/srv/nfs/media" = {
      device = "/tank/media/library";
      fsType = "none";
      options = [
        "bind"
        "nofail"
      ];
      depends = [ "/tank/media" ];
    };

    services.nfs.server = {
      enable = true;
      createMountPoints = true;

      # Hermes writes as the atlas media group (169) so Aurral can manage the
      # library and clean up slskd's completed downloads. Exposed both on the
      # tailnet and over the LAN, where atlas is 192.168.4.44.
      exports = {
        "/srv/nfs" = {
          "100.64.0.0/10" = [
            "ro"
            "fsid=0"
            "crossmnt"
            "no_subtree_check"
          ];
          "192.168.4.0/24" = [
            "ro"
            "fsid=0"
            "crossmnt"
            "no_subtree_check"
          ];
        };

        "/srv/nfs/media" = {
          "100.64.0.0/10" = [
            "rw"
            "nohide"
            "no_subtree_check"
            "all_squash"
            "anonuid=1000"
            "anongid=169"
          ];
          "192.168.4.0/24" = [
            "rw"
            "nohide"
            "no_subtree_check"
            "all_squash"
            "anonuid=1000"
            "anongid=169"
          ];
        };
      };
    };

    networking.firewall.interfaces."tailscale0".allowedTCPPorts = [ 2049 ];

    # The host uses the iptables firewall backend, where the nftables-only
    # extraInputRules option is ignored. Use iptables rather than ip46tables
    # because the rule is IPv4-only.
    networking.firewall.extraCommands = ''
      iptables -w -A nixos-fw -s 192.168.4.0/24 -p tcp --dport 2049 -j nixos-fw-accept
    '';
  };
}
