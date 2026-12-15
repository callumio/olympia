{ inputs, ... }:
{
  perSystem =
    { system, ... }:
    let
      deploy-rs = inputs.deploy-rs.packages.${system}.deploy-rs;
    in
    {
      packages.deploy-rs = deploy-rs;

      apps.deploy = {
        type = "app";
        program = "${deploy-rs}/bin/deploy";
        meta.description = "Deploy a host with deploy-rs";
      };
    };
}
