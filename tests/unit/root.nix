{ lib, extraArgs, ... }:
let
  inherit (extraArgs.useEf "root")
    effectsToNixModules
    runFeatures
    ;
in
let
  features = {
    "base" =
      { lib, ... }:
      {
        schemas.value = {
          n = lib.mkOption { type = lib.types.int; };
        };
        computation = { ... }: {
          value = {
            n = 1;
          };
          extensions = { };
        };
      };

    "app" =
      { lib, efLib, ... }:
      {
        requires = [ (efLib.useImplicitly "base") ];
        schemas.value = {
          n = lib.mkOption { type = lib.types.int; };
        };
        computation = { requisites, ... }: {
          value = {
            n = requisites."base".n + 1;
          };
          extensions = { };
        };
      };

    "extra" =
      { lib, extraArgs, ... }:
      {
        schemas.value = {
          greeting = lib.mkOption { type = lib.types.str; };
        };
        computation = { ... }: {
          value = { inherit (extraArgs) greeting; };
          extensions = { };
        };
      };

    "unused" =
      { lib, ... }:
      {
        schemas = {
          value = { };
          extensions = { };
        };
        computation = { ... }: builtins.throw "unused feature should not be computed";
      };

    "target" =
      { lib, ... }:
      {
        schemas = {
          value = {
            got = lib.mkOption { type = lib.types.str; };
          };
          extensions.profile = {
            content = lib.mkOption { type = lib.types.str; };
          };
        };
        computation = { rawExtensions, ... }: {
          value = {
            got = rawExtensions.profile."extender".content;
          };
          extensions = { };
        };
      };

    "extender" =
      { lib, ... }:
      {
        extends = [ "target" ];
        schemas = {
          value = { };
          extensions = { };
        };
        computation = { ... }: {
          value = { };
          extensions."target".profile = {
            content = "from-extender";
          };
        };
      };
  };

  effectfulFeatures = {
    "a" =
      { lib, ... }:
      {
        schemas = {
          value = { };
          extensions = { };
        };
        computation = { ... }: {
          value = { };
          extensions = { };
          effects.nixos = { ... }: {
            config.result = [ "a" ];
          };
          effects.other = { ... }: {
            config.result = [ "a-other" ];
          };
        };
      };

    "b" =
      { lib, ... }:
      {
        schemas = {
          value = { };
          extensions = { };
        };
        computation = { ... }: {
          value = { };
          extensions = { };
          effects.nixos = {
            config.result = [ "b" ];
          };
          effects.other = {
            config.result = [ "b-other" ];
          };
        };
      };

    "user-file" =
      { lib, ... }:
      {
        schemas = {
          value = { };
          extensions = { };
        };
        computation = { ... }: {
          value = { };
          extensions = { };
          effects.nixos = {
            _file = "<user-provided>";
            config.result = [ "user" ];
          };
        };
      };

    "disabled" =
      { lib, ... }:
      {
        schemas = {
          value = { };
          extensions = { };
        };
        computation = { ... }: {
          value = { };
          extensions = { };
          effects.nixos = {
            config.result = [ "disabled" ];
          };
        };
      };
  };
in
{
  "explicit and implicit `requires` are computed with extra arguments" = {
    expr =
      let
        result =
          (runFeatures {
            enabledFeatures = [
              "app"
              "extra"
            ];
            extraArgs = {
              greeting = "hello";
            };
          } features).result;
      in
      {
        paths = lib.attrsets.attrNames result;
        base = result."base".value;
        app = result."app".value;
        extra = result."extra".value;
        hasUnused = result ? "unused";
      };
    expected = {
      paths = [
        "app"
        "base"
        "extra"
      ];
      base = {
        n = 1;
      };
      app = {
        n = 2;
      };
      extra = {
        greeting = "hello";
      };
      hasUnused = false;
    };
  };

  "incoming extensions reach enabled targets" = {
    expr =
      let
        result =
          (runFeatures {
            enabledFeatures = [
              "target"
              "extender"
            ];
            extraArgs = { };
          } features).result;
      in
      {
        target = result."target".value;
        extender = result."extender".extensions;
      };
    expected = {
      target = {
        got = "from-extender";
      };
      extender = {
        "target".profile = {
          content = "from-extender";
        };
      };
    };
  };

  "extensions to disabled targets are validated but not delivered" = {
    expr =
      let
        result =
          (runFeatures {
            enabledFeatures = [ "extender" ];
            extraArgs = { };
          } features).result;
      in
      {
        paths = lib.attrsets.attrNames result;
        extender = result."extender".extensions;
        hasTarget = result ? "target";
      };
    expected = {
      paths = [ "extender" ];
      extender = {
        "target".profile = {
          content = "from-extender";
        };
      };
      hasTarget = false;
    };
  };

  "effect modules are merged by kind" = {
    expr =
      let
        result = runFeatures {
          enabledFeatures = [
            "a"
            "b"
            "user-file"
          ];
          extraArgs = { };
        } effectfulFeatures;
        merged = effectsToNixModules result;
        optionsModule = {
          options.result = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
          };
        };
        sort = lib.lists.sort (a: b: a < b);
        nixosImports = merged."nixos".imports;
      in
      {
        effectKinds = lib.attrsets.attrNames merged;
        nixosImportCount = lib.lists.length nixosImports;
        otherImportCount = lib.lists.length merged."other".imports;
        nixosValues =
          sort
            (lib.evalModules {
              modules = [
                optionsModule
                merged."nixos"
              ];
            }).config.result;
        otherValues =
          sort
            (lib.evalModules {
              modules = [
                optionsModule
                merged."other"
              ];
            }).config.result;
        empty = effectsToNixModules { result = { }; };
      };
    expected = {
      effectKinds = [
        "nixos"
        "other"
      ];
      nixosImportCount = 3;
      otherImportCount = 2;
      nixosValues = [
        "a"
        "b"
        "user"
      ];
      otherValues = [
        "a-other"
        "b-other"
      ];
      empty = { };
    };
  };

  "hierarchical requires resolve against the current scope" = {
    expr =
      let
        result =
          (runFeatures
            {
              enabledFeatures = [ "app/main" ];
              extraArgs = { };
            }
            {
              "app/base" =
                { lib, ... }:
                {
                  schemas = {
                    value.n = lib.mkOption { type = lib.types.int; };
                    extensions = { };
                  };
                  computation = { ... }: {
                    value = {
                      n = 1;
                    };
                    extensions = { };
                  };
                };
              "app/main" =
                { lib, efLib, ... }:
                {
                  requires = [ (efLib.useImplicitly "base") ];
                  schemas = {
                    value.n = lib.mkOption { type = lib.types.int; };
                    extensions = { };
                  };
                  computation = { requisites, ... }: {
                    value = {
                      n = requisites."base".n + 1;
                    };
                    extensions = { };
                  };
                };
            }
          ).result;
      in
      {
        paths = lib.attrsets.attrNames result;
        main = result."app/main".value;
      };
    expected = {
      paths = [
        "app/base"
        "app/main"
      ];
      main = {
        n = 2;
      };
    };
  };

  "hierarchical extensions reach the extended target" = {
    expr =
      let
        result =
          (runFeatures
            {
              enabledFeatures = [
                "app/target"
                "app/extender"
              ];
              extraArgs = { };
            }
            {
              "app/target" =
                { lib, ... }:
                {
                  schemas = {
                    value.got = lib.mkOption { type = lib.types.str; };
                    extensions.profile = {
                      content = lib.mkOption { type = lib.types.str; };
                    };
                  };
                  computation = { rawExtensions, ... }: {
                    value = {
                      got = rawExtensions.profile."app/extender".content;
                    };
                    extensions = { };
                  };
                };
              "app/extender" =
                { lib, ... }:
                {
                  extends = [ "target" ];
                  schemas = {
                    value = { };
                    extensions = { };
                  };
                  computation = { ... }: {
                    value = { };
                    extensions."target".profile = {
                      content = "from-extender";
                    };
                  };
                };
            }
          ).result;
      in
      {
        target = result."app/target".value;
        extender = result."app/extender".extensions;
      };
    expected = {
      target = {
        got = "from-extender";
      };
      extender."app/target".profile = {
        content = "from-extender";
      };
    };
  };

  "feature paths are validated" = {
    expr =
      let
        runWithPath =
          path:
          runFeatures
            {
              enabledFeatures = [ path ];
              extraArgs = { };
            }
            {
              ${path} = { ... }: {
                computation = { ... }: { };
              };
            };
        throws = path: !(builtins.tryEval (builtins.deepSeq (runWithPath path) true)).success;
      in
      {
        validPaths = lib.attrsets.attrNames (runWithPath "valid_Name-123").result;
        nestedPaths = lib.attrsets.attrNames (runWithPath "scope/feature").result;
        emptySegmentRejected = throws "scope//feature";
        leadingSlashRejected = throws "/scope/feature";
        trailingSlashRejected = throws "scope/feature/";
        spaceRejected = throws "bad name";
        dotRejected = throws "bad.name";
        emptyRejected = throws "";
      };
    expected = {
      validPaths = [ "valid_Name-123" ];
      nestedPaths = [ "scope/feature" ];
      emptySegmentRejected = true;
      leadingSlashRejected = true;
      trailingSlashRejected = true;
      spaceRejected = true;
      dotRejected = true;
      emptyRejected = true;
    };
  };
}
