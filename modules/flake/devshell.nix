{ inputs, ... }:
{
  perSystem =
    { config, system, ... }:
    {
      devShells.default = config.pre-commit.devShell.overrideAttrs (old: {
        nativeBuildInputs = old.nativeBuildInputs ++ [
          inputs.agenix.packages.${system}.default
        ];
      });
    };
}
