{ inputs, ... }:

{
  flake.modules.nixos.impermanent =
    {
      config,
      lib,
      options,
      pkgs,
      ...
    }:
    let
      persist = config.olympia.persistencePath;
    in
    {
      imports = [
        inputs.impermanence.nixosModules.impermanence
      ];

      fileSystems.${persist}.neededForBoot = true;

      boot.initrd.systemd = {
        services.rollback = {
          description = "Rollback root filesystem to blank";

          wantedBy = [ "initrd.target" ];

          after = [
            "zfs-import-rpool.service"
          ];

          before = [
            "sysroot.mount"
          ];

          path = [
            config.boot.zfs.package
          ];

          unitConfig.DefaultDependencies = "no";

          serviceConfig.Type = "oneshot";

          script = ''
            zfs rollback -r rpool/root@blank
          '';
        };
      };

      # DynamicUser services keep StateDirectory=foo under
      # /var/lib/private/foo and systemd requires /var/lib/private to be 0700.
      # Impermanence creates parent mount points as 0755, so tighten it before
      # any service starts.
      system.activationScripts.var-lib-private = {
        deps = [ "createPersistentStorageDirs" ];
        text = ''
          ${pkgs.coreutils}/bin/install -d -m 0700 -o root -g root /var/lib/private
        '';
      };

      environment.persistence.${persist} = {
        hideMounts = true;

        directories = lib.mkMerge [
          [
            "/var/lib/nixos"
            "/var/lib/systemd"
            "/var/log"
          ]
          (lib.mkIf (options.services ? caddy && config.services.caddy.enable) (
            lib.mkBefore [ "/var/lib/caddy" ]
          ))
        ];

        files = [
          "/etc/machine-id"
        ];
      };
    };
}
