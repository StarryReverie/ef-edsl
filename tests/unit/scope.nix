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
          "base" = {
            requires = [ ];
            extends = [ ];
          };
          "root" = {
            requires = [ ];
            extends = [ ];
          };
          "global" = {
            requires = [ ];
            extends = [ ];
          };
          "scope/base" = {
            requires = [ ];
            extends = [ ];
          };
          "scope/target" = {
            requires = [ ];
            extends = [ ];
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
        "base"
        "global"
        "main"
        "root"
        "scope/base"
        "scope/main"
        "scope/target"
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

  "unanchored paths prefer the innermost scope" = {
    expr =
      let
        flat = featuresToFlatScope {
          "a/b/c" = {
            requires = [
              {
                path = "x";
                isExplicit = false;
              }
              {
                path = "@sub/x";
                isExplicit = false;
              }
              {
                path = "@current/x";
                isExplicit = false;
              }
              {
                path = "@root/x";
                isExplicit = false;
              }
            ];
            extends = [ "x" ];
          };
          "a/b/x" = {
            requires = [ ];
            extends = [ ];
          };
          "a/b/c/x" = {
            requires = [ ];
            extends = [ ];
          };
          "a/x" = {
            requires = [ ];
            extends = [ ];
          };
          "x" = {
            requires = [ ];
            extends = [ ];
          };
        };
      in
      {
        shadowed = flat."a/b/c".pathResolution."x";
        sub = flat."a/b/c".pathResolution."@sub/x";
        current = flat."a/b/c".pathResolution."@current/x";
        root = flat."a/b/c".pathResolution."@root/x";
        resolvedRequires = lib.lists.map (declaration: declaration.path) flat."a/b/c".resolvedRequires;
        resolvedExtends = flat."a/b/c".resolvedExtends;
      };
    expected = {
      shadowed = "a/b/x";
      sub = "a/b/c/x";
      current = "a/b/x";
      root = "x";
      resolvedRequires = [
        "a/b/x"
        "a/b/c/x"
        "a/b/x"
        "x"
      ];
      resolvedExtends = [ "a/b/x" ];
    };
  };

  "unanchored paths fall back to outer scopes" = {
    expr =
      let
        flat = featuresToFlatScope {
          "a/b/c" = {
            requires = [
              {
                path = "x";
                isExplicit = false;
              }
            ];
            extends = [ ];
          };
          "d" = {
            requires = [
              {
                path = "x";
                isExplicit = false;
              }
            ];
            extends = [ ];
          };
          "a/x" = {
            requires = [ ];
            extends = [ ];
          };
          "x" = {
            requires = [ ];
            extends = [ ];
          };
        };
      in
      {
        parent = flat."a/b/c".pathResolution."x";
        root = flat."d".pathResolution."x";
      };
    expected = {
      parent = "a/x";
      root = "x";
    };
  };

  "unresolved unanchored paths are rejected" = {
    expr = throws (featuresToFlatScope {
      "a" = {
        requires = [
          {
            path = "ghost";
            isExplicit = false;
          }
        ];
        extends = [ ];
      };
    });
    expected = true;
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
