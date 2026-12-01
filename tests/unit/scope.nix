{ lib, extraArgs, ... }:
let
  inherit (extraArgs.useEf "scope")
    featuresToFlatScope
    ;

  throws = expression: !(builtins.tryEval (builtins.deepSeq expression true)).success;
in
{
  "relative dependency paths are resolved to canonical paths" = {
    expr =
      let
        flat = featuresToFlatScope {
          "scope/main" = {
            requires = [
              {
                path = "base";
                isExplicit = false;
              }
              {
                path = "@root/root";
                isExplicit = true;
              }
              {
                path = "@sub/child";
                isExplicit = false;
              }
            ];
            extends = [
              "target"
              "@root/global"
            ];
          };
          "main" = {
            requires = [
              {
                path = "base";
                isExplicit = false;
              }
            ];
            extends = [ ];
          };
        };
      in
      {
        paths = lib.attrsets.attrNames flat;
        mainResolution = flat."scope/main".pathResolution;
        mainRequires = flat."scope/main".resolvedRequires;
        mainExtends = flat."scope/main".resolvedExtends;
        rootRequires = flat."main".resolvedRequires;
      };
    expected = {
      paths = [
        "main"
        "scope/main"
      ];
      mainResolution = {
        base = "scope/base";
        "@root/global" = "global";
        "@root/root" = "root";
        "@sub/child" = "scope/main/child";
        target = "scope/target";
      };
      mainRequires = [
        {
          path = "scope/base";
          isExplicit = false;
        }
        {
          path = "root";
          isExplicit = true;
        }
        {
          path = "scope/main/child";
          isExplicit = false;
        }
      ];
      mainExtends = [
        "scope/target"
        "global"
      ];
      rootRequires = [
        {
          path = "base";
          isExplicit = false;
        }
      ];
    };
  };

  "invalid feature paths and relative paths are rejected" = {
    expr = {
      invalidFeaturePath = throws (featuresToFlatScope {
        "bad name" = {
          requires = [ ];
          extends = [ ];
        };
      });
      emptyFeaturePath = throws (featuresToFlatScope {
        "" = {
          requires = [ ];
          extends = [ ];
        };
      });
      invalidRequirementPath = throws (featuresToFlatScope {
        "a" = {
          requires = [
            {
              path = "bad name";
              isExplicit = false;
            }
          ];
          extends = [ ];
        };
      });
      emptyExtensionPath = throws (featuresToFlatScope {
        "a" = {
          requires = [ ];
          extends = [ "" ];
        };
      });
      invalidExtensionPath = throws (featuresToFlatScope {
        "a" = {
          requires = [ ];
          extends = [ "bad name" ];
        };
      });
    };
    expected = {
      invalidFeaturePath = true;
      emptyFeaturePath = true;
      invalidRequirementPath = true;
      emptyExtensionPath = true;
      invalidExtensionPath = true;
    };
  };
}
