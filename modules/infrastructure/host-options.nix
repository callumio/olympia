{ config, lib, ... }:

{
  options.hosts = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          system = lib.mkOption {
            type = lib.types.enum config.systems;
          };

          module = lib.mkOption {
            type = lib.types.deferredModule;
            description = "NixOS module defining this host.";
          };
        };
      }
    );

    default = { };
  };
}
