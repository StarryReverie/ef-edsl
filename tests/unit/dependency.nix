{ lib, extraArgs, ... }:
let
  makeDependencyGraphRaw = (extraArgs.useEf "dependency").makeDependencyGraph;
  inherit (extraArgs.useEf "scope")
    featuresToFlatScope
    ;
  inherit (extraArgs.useEf "dsl")
    useExplicitly
    useImplicitly
    ;
in
let
  makeDependencyGraph =
    allFeatures: explicitlyEnabledFeaturePaths:
    makeDependencyGraphRaw (featuresToFlatScope allFeatures) explicitlyEnabledFeaturePaths;

  makeFeature =
    {
      requires ? [ ],
      extends ? [ ],
    }:
    {
      inherit requires extends;
      computation = { ... }: { };
    };

  normalizeGraph = lib.attrsets.mapAttrs (
    _: node: {
      required = lib.lists.sort (a: b: a < b) node.required;
      extendedBy = lib.lists.sort (a: b: a < b) node.extendedBy;
    }
  );

  toGraph =
    allFeatures: explicitlyEnabledFeaturePaths:
    normalizeGraph (makeDependencyGraph allFeatures explicitlyEnabledFeaturePaths);

  throws = expression: !(builtins.tryEval (builtins.deepSeq expression true)).success;
in
{
  "dependency graphs contain required features and their closure" = {
    expr = {
      empty = toGraph { } [ ];
      single = toGraph {
        "a" = makeFeature { };
      } [ "a" ];
      independent =
        toGraph
          {
            "a" = makeFeature { };
            "b" = makeFeature { };
          }
          [
            "a"
            "b"
          ];
      outsideClosure = toGraph {
        "a" = makeFeature { };
      } [ ];
      isAttributeSet = builtins.isAttrs (
        makeDependencyGraph {
          "a" = makeFeature { };
        } [ "a" ]
      );
      implicitClosure = toGraph {
        "a" = makeFeature { };
        "b" = makeFeature {
          requires = [
            (useImplicitly "a")
            (useImplicitly "a")
          ];
        };
        "c" = makeFeature {
          requires = [ (useImplicitly "b") ];
        };
      } [ "c" ];
      explicitEnabled =
        toGraph
          {
            "x" = makeFeature { };
            "y" = makeFeature {
              requires = [ (useExplicitly "x") ];
            };
          }
          [
            "x"
            "y"
          ];
      nested = toGraph {
        "app/base" = makeFeature { };
        "app/main" = makeFeature {
          requires = [ (useImplicitly "base") ];
        };
      } [ "app/main" ];
    };
    expected = {
      empty = { };
      single = {
        "a" = {
          required = [ ];
          extendedBy = [ ];
        };
      };
      independent = {
        "a" = {
          required = [ ];
          extendedBy = [ ];
        };
        "b" = {
          required = [ ];
          extendedBy = [ ];
        };
      };
      outsideClosure = { };
      isAttributeSet = true;
      implicitClosure = {
        "a" = {
          required = [ ];
          extendedBy = [ ];
        };
        "b" = {
          required = [ "a" ];
          extendedBy = [ ];
        };
        "c" = {
          required = [ "b" ];
          extendedBy = [ ];
        };
      };
      explicitEnabled = {
        "x" = {
          required = [ ];
          extendedBy = [ ];
        };
        "y" = {
          required = [ "x" ];
          extendedBy = [ ];
        };
      };
      nested = {
        "app/base" = {
          required = [ ];
          extendedBy = [ ];
        };
        "app/main" = {
          required = [ "app/base" ];
          extendedBy = [ ];
        };
      };
    };
  };

  "dependency graphs contain extensions of enabled features" = {
    expr = {
      extensions =
        toGraph
          {
            "a" = makeFeature { };
            "b" = makeFeature {
              extends = [
                "a"
                "a"
              ];
            };
            "c" = makeFeature {
              extends = [ "a" ];
            };
          }
          [
            "a"
            "b"
            "c"
          ];
      onlyExtender = toGraph {
        "a" = makeFeature { };
        "b" = makeFeature {
          extends = [ "a" ];
        };
      } [ "b" ];
      disabledExtender = toGraph {
        "a" = makeFeature { };
        "c" = makeFeature {
          extends = [ "a" ];
        };
      } [ "a" ];
      mixed =
        toGraph
          {
            "a" = makeFeature { };
            "b" = makeFeature {
              requires = [ (useImplicitly "c") ];
              extends = [ "a" ];
            };
            "c" = makeFeature {
              requires = [ (useImplicitly "d") ];
            };
            "d" = makeFeature { };
          }
          [
            "a"
            "b"
            "c"
            "d"
          ];
      nested =
        toGraph
          {
            "app/target" = makeFeature { };
            "app/extender" = makeFeature {
              extends = [ "target" ];
            };
          }
          [
            "app/target"
            "app/extender"
          ];
    };
    expected = {
      extensions = {
        "a" = {
          required = [ ];
          extendedBy = [
            "b"
            "c"
          ];
        };
        "b" = {
          required = [ ];
          extendedBy = [ ];
        };
        "c" = {
          required = [ ];
          extendedBy = [ ];
        };
      };
      onlyExtender = {
        "b" = {
          required = [ ];
          extendedBy = [ ];
        };
      };
      disabledExtender = {
        "a" = {
          required = [ ];
          extendedBy = [ ];
        };
      };
      mixed = {
        "a" = {
          required = [ ];
          extendedBy = [ "b" ];
        };
        "b" = {
          required = [ "c" ];
          extendedBy = [ ];
        };
        "c" = {
          required = [ "d" ];
          extendedBy = [ ];
        };
        "d" = {
          required = [ ];
          extendedBy = [ ];
        };
      };
      nested = {
        "app/extender" = {
          required = [ ];
          extendedBy = [ ];
        };
        "app/target" = {
          required = [ ];
          extendedBy = [ "app/extender" ];
        };
      };
    };
  };

  "invalid declarations are rejected" = {
    expr = {
      unknownExplicit = throws (
        makeDependencyGraph
          {
            "a" = makeFeature { };
          }
          [
            "a"
            "ghost"
          ]
      );
      missingRequirement = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            requires = [ (useImplicitly "ghost") ];
          };
        } [ "a" ]
      );
      missingExtension = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            extends = [ "ghost" ];
          };
        } [ "a" ]
      );
      selfRequirement = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            requires = [ (useImplicitly "a") ];
          };
        } [ "a" ]
      );
      selfExtension = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            extends = [ "a" ];
          };
        } [ "a" ]
      );
      unenabledExplicitRequirement = throws (
        makeDependencyGraph {
          "a" = makeFeature { };
          "b" = makeFeature {
            requires = [ (useExplicitly "a") ];
          };
        } [ "b" ]
      );
      inactiveInvalidRequirement = throws (
        makeDependencyGraph {
          "a" = makeFeature { };
          "z" = makeFeature {
            requires = [ (useImplicitly "ghost") ];
          };
        } [ "a" ]
      );
    };
    expected = {
      unknownExplicit = true;
      missingRequirement = true;
      missingExtension = true;
      selfRequirement = true;
      selfExtension = true;
      unenabledExplicitRequirement = true;
      inactiveInvalidRequirement = true;
    };
  };

  "a declaration error reports the offending feature and requirement" = {
    expr = makeDependencyGraph {
      "a" = makeFeature { };
      "z" = makeFeature {
        requires = [ (useImplicitly "@root/ghost") ];
      };
    } [ "a" ];
    expectedError = {
      type = "ThrownError";
      msg = "depends on non-existent feature '@root/ghost' \\(resolved to 'ghost'\\)";
    };
  };

  "cyclic dependencies are rejected" = {
    expr = {
      requires = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            requires = [ (useImplicitly "b") ];
          };
          "b" = makeFeature {
            requires = [ (useImplicitly "a") ];
          };
        } [ "a" ]
      );
      transitiveRequires = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            requires = [ (useImplicitly "b") ];
          };
          "b" = makeFeature {
            requires = [ (useImplicitly "c") ];
          };
          "c" = makeFeature {
            requires = [ (useImplicitly "a") ];
          };
        } [ "a" ]
      );
      prefixedRequires = throws (
        makeDependencyGraph {
          "a" = makeFeature {
            requires = [ (useImplicitly "b") ];
          };
          "b" = makeFeature {
            requires = [ (useImplicitly "c") ];
          };
          "c" = makeFeature {
            requires = [ (useImplicitly "b") ];
          };
        } [ "a" ]
      );
      extensions = throws (
        makeDependencyGraph
          {
            "a" = makeFeature {
              extends = [ "b" ];
            };
            "b" = makeFeature {
              extends = [ "a" ];
            };
          }
          [
            "a"
            "b"
          ]
      );
      mixed = throws (
        makeDependencyGraph
          {
            "a" = makeFeature { };
            "b" = makeFeature {
              requires = [ (useImplicitly "a") ];
              extends = [ "a" ];
            };
          }
          [
            "a"
            "b"
          ]
      );
      outsideClosure = throws (
        makeDependencyGraph {
          "a" = makeFeature { };
          "x" = makeFeature {
            requires = [ (useImplicitly "y") ];
          };
          "y" = makeFeature {
            requires = [ (useImplicitly "x") ];
          };
        } [ "a" ]
      );
    };
    expected = {
      requires = true;
      transitiveRequires = true;
      prefixedRequires = true;
      extensions = true;
      mixed = true;
      outsideClosure = false;
    };
  };

  "a cycle error reports a cyclic dependency path" = {
    expr = makeDependencyGraph {
      "a" = makeFeature {
        requires = [ (useImplicitly "b") ];
      };
      "b" = makeFeature {
        requires = [ (useImplicitly "a") ];
      };
    } [ "a" ];
    expectedError = {
      type = "ThrownError";
      msg = "encountered cyclic dependency path";
    };
  };
}
