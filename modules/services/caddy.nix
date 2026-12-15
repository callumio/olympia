_:

{
  flake.modules.nixos.caddy = _: {
    services.caddy.enable = true;

    networking.firewall.allowedTCPPorts = [
      80
      443
    ];

    # Caddy's ACME account and certificates; otherwise every boot obtains new
    # certificates.
    olympia.persistence.directories = [ "/var/lib/caddy" ];
  };
}
