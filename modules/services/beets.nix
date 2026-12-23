_: {
  flake.modules.nixos.beets =
    {
      config,
      pkgs,
      ...
    }:
    let
      mediaMount = config.olympia.storage.mediaMount;
      mediaPath = config.olympia.storage.mediaPath;
      libraryDir = "${mediaMount}/library/music";
      stateDir = "/var/lib/beets";
    in
    {
      config = {
        users.users.beets = {
          isSystemUser = true;
          group = "media";
          home = stateDir;
          createHome = false;
        };

        environment.etc."beets/config.yaml".text = ''
          directory: ${libraryDir}
          library: ${stateDir}/library.db
          statefile: ${stateDir}/state.pickle
          plugins: inline mbsync lastgenre duplicates missing info edit badfiles musicbrainz
          import:
            copy: no
            move: no
            write: yes
            quiet: yes
            quiet_fallback: skip
            duplicate_action: skip
            resume: no
          lastgenre:
            auto: yes
            count: 1
            force: yes
            source: album
            canonical: yes
          item_fields:
            dt: f"{disc}-{track:02d}" if disctotal > 1 else f"{track:02d}"
          paths:
            default: $albumartist/$album%aunique{}/$dt $title
            comp: Various Artists/$album%aunique{}/$dt $title
            singleton: Non-Album/$artist/$title
          ignore:
            - "_flows"
            - "_playlists"
            - "_fallback"
        '';

        systemd.services.beets-import = {
          description = "Index the music library in beets";
          after = [ "nixarr-media-library.service" ];
          unitConfig.RequiresMountsFor = [
            mediaPath
            mediaMount
          ];
          environment.BEETSDIR = "/etc/beets";

          serviceConfig = {
            Type = "oneshot";
            User = "beets";
            Group = "media";
            UMask = "0002";
            StateDirectory = "beets";
            StateDirectoryMode = "0775";
            ExecStart = "${pkgs.beets}/bin/beet import -i -q ${libraryDir}";
            TimeoutStartSec = "infinity";
          };
        };

        systemd.timers.beets-import = {
          description = "Periodically index the music library in beets";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            Unit = "beets-import.service";
            OnBootSec = "2min";
            OnUnitActiveSec = "15min";
            AccuracySec = "1min";
          };
        };

        systemd.services.beets-maintenance = {
          description = "Sync beets metadata from MusicBrainz and genres from Last.fm";
          after = [ "nixarr-media-library.service" ];
          unitConfig.RequiresMountsFor = [
            mediaPath
            mediaMount
          ];
          environment.BEETSDIR = "/etc/beets";
          serviceConfig = {
            Type = "oneshot";
            User = "beets";
            Group = "media";
            UMask = "0002";
            StateDirectory = "beets";
            StateDirectoryMode = "0775";
            ExecStart = pkgs.writeShellScript "beets-maintenance" ''
              set -e
              ${pkgs.beets}/bin/beet mbsync -M added:-15d..
              ${pkgs.beets}/bin/beet lastgenre 'genre::^$'
              ${pkgs.beets}/bin/beet move added:-15d..
            '';
            TimeoutStartSec = "infinity";
          };
        };

        systemd.timers.beets-maintenance = {
          description = "Periodically sync beets metadata and genres";
          wantedBy = [ "timers.target" ];
          timerConfig = {
            Unit = "beets-maintenance.service";
            OnCalendar = "weekly";
            Persistent = true;
            RandomizedDelaySec = "1h";
          };
        };

        olympia.persistence.directories = [ stateDir ];
      };
    };
}
