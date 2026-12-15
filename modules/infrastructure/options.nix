_:

{
  flake.modules.nixos.options =
    {
      config,
      lib,
      options,
      ...
    }:
    {
      options.olympia = {
        persistencePath = lib.mkOption {
          type = lib.types.str;
          default = "/persist";
          description = "Mount point used for persistent state.";
        };

        persistence.directories = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Directories to persist when the impermanence module is enabled.";
        };
      };

      config = lib.mkIf (options.environment ? persistence) {
        environment.persistence.${config.olympia.persistencePath}.directories =
          config.olympia.persistence.directories;
      };
    };
}
