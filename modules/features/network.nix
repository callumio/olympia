_:

{
  flake.modules.nixos.network =
    { config, lib, ... }:
    {
      options.olympia.mesh = {
        publicDomain = lib.mkOption {
          type = lib.types.str;
          default = "cleslie.uk";
          description = "Public DNS domain used for services exposed through Caddy.";
        };

        headscaleHost = lib.mkOption {
          type = lib.types.str;
          default = "headscale.${config.olympia.mesh.publicDomain}";
          description = "Public hostname of the Headscale coordination server.";
        };

        baseDomain = lib.mkOption {
          type = lib.types.str;
          default = "net.${config.olympia.mesh.publicDomain}";
          description = "MagicDNS base domain for the tailnet.";
        };

        tailnetCidr = lib.mkOption {
          type = lib.types.str;
          default = "100.64.0.0/10";
          description = "IPv4 prefix assigned to the Headscale tailnet.";
        };
      };

      options.olympia.lan = {
        cidr = lib.mkOption {
          type = lib.types.str;
          default = "192.168.4.0/24";
          description = "LAN subnet used for direct host-to-host access.";
        };

        atlasAddress = lib.mkOption {
          type = lib.types.str;
          default = "192.168.4.44";
          description = "LAN address of the atlas host.";
        };
      };
    };
}
