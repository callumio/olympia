{ lib, ... }:

{
  flake.modules.nixos.timezone = _: {
    time.timeZone = lib.mkDefault "Europe/London";
  };
}
