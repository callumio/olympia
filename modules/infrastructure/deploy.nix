{ config, inputs, ... }:
let
  lib = inputs.nixpkgs.lib;

  deployableHosts = lib.filterAttrs (
    _: host: host.config.olympia.deploy.enable
  ) config.flake.nixosConfigurations;
in
{
  flake.deploy.nodes = builtins.mapAttrs (name: host: {
    hostname =
      if host.config.olympia.deploy.hostname != null then
        host.config.olympia.deploy.hostname
      else
        "${name}.${host.config.olympia.mesh.baseDomain}";

    profiles.system = {
      user = "root";
      sshUser = host.config.olympia.deploy.user;
      sshOpts = host.config.olympia.deploy.sshOpts;

      path = inputs.deploy-rs.lib.${host.config.nixpkgs.system}.activate.nixos host;

      # CI only evaluates and orchestrates. The target builds its own system.
      remoteBuild = true;

      magicRollback = true;
      autoRollback = true;
    };
  }) deployableHosts;
}
