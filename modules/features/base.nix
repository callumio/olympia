{ config, ... }:

{
  flake.modules.nixos.base = {
    imports = [
      config.flake.modules.nixos.options
      config.flake.modules.nixos.network
      config.flake.modules.nixos.ports
      config.flake.modules.nixos.registry
      config.flake.modules.nixos.timezone
      config.flake.modules.nixos.agenix
      config.flake.modules.nixos.deploy
      config.flake.modules.nixos.admins
      config.flake.modules.nixos.storage-options
      config.flake.modules.nixos.storage-disko
    ];
  };
}
