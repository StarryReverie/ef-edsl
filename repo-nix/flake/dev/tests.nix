{
  self,
  lib,
  inputs,
  ...
}:
{
  flake.libTests = import ../../../tests/unit.nix {
    inherit lib;
  };

  perSystem =
    { system, pkgsDev, ... }:
    let
      integrationTests = import ../../../tests/integration.nix {
        inherit inputs system;
        pkgs = pkgsDev;
      };
    in
    {
      legacyPackages.integrationTests = integrationTests;

      checks =
        (lib.attrsets.mapAttrs' (
          name: case: lib.attrsets.nameValuePair "integration-test-${name}" case.test
        ) integrationTests)
        // {
          lib-test = pkgsDev.runCommand "tests" { } ''
            export HOME="$(realpath .)"
            ${pkgsDev.nix-unit}/bin/nix-unit --eval-store "$HOME" \
              --extra-experimental-features flakes \
              ${
                lib.pipe inputs [
                  (lib.mapAttrsToList (name: input: "--override-input ${name} ${input}"))
                  (lib.concatStringsSep " ")
                ]
              } \
              --flake '${self}#libTests'
            touch $out
          '';
        };
    };
}
