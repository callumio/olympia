_:

{
  flake.modules.nixos.admin-user = _: {
    olympia.admins.admin = {
      description = "Admin user";
      extraGroups = [ "wheel" ];
      uid = 1000;
      opensshKeys = [
        "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIHW89GwFXo01iKQKY6NVRTN61/1SIoYhN3sAo18hLY17 ssh@cleslie.uk"
      ];
    };
  };
}
