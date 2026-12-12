{ extraArgs, ... }:
let
  inherit (extraArgs.useEf "root")
    runFeatures
    ;

  listTarget =
    { lib, ... }:
    {
      schemas = {
        value.items = lib.mkOption { type = lib.types.listOf lib.types.str; };
        extensions."items" = lib.mkOption { type = lib.types.listOf lib.types.str; };
      };

      computation = { extensions, ... }: {
        value.items = extensions."items";
      };
    };

  runWith =
    features: # AttrSet | Feature definitions
    enabledFeatures: # [String] | Enabled feature paths
    (runFeatures {
      inherit enabledFeatures;
      extraArgs = { };
    } features).result;
in
{
  "extension order honors mkBefore and mkAfter" = {
    expr =
      (runWith
        {
          "target" = listTarget;
          "a" =
            { ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = [ "a" ];
              };
            };
          "b" =
            { lib, ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = lib.mkBefore [ "b" ];
              };
            };
          "c" =
            { ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = [ "c" ];
              };
            };
          "d" =
            { lib, ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = lib.mkAfter [ "d" ];
              };
            };
        }
        [
          "target"
          "a"
          "b"
          "c"
          "d"
        ]
      )."target".value.items;
    expected = [
      "b"
      "a"
      "c"
      "d"
    ];
  };

  "extension definitions built with module properties are merged" = {
    expr =
      (runWith
        {
          "target" = listTarget;
          "fragmented" =
            { lib, ... }:
            {
              extends = [ "target" ];
              computation =
                { ... }:
                lib.mkMerge [
                  (lib.mkIf true {
                    extensions = lib.mkMerge [
                      { "target"."items" = [ "normal" ]; }
                    ];
                  })
                  (lib.mkIf true {
                    extensions."target"."items" = lib.mkBefore [ "before" ];
                  })
                ];
            };
          "other" =
            { ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = [ "other" ];
              };
            };
        }
        [
          "target"
          "fragmented"
          "other"
        ]
      )."target".value.items;
    expected = [
      "before"
      "normal"
      "other"
    ];
  };

  "extension order is preserved in nested scopes" = {
    expr =
      (runWith
        {
          "app/target" = listTarget;
          "app/z" =
            { lib, ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = lib.mkBefore [ "z" ];
              };
            };
          "app/a" =
            { ... }:
            {
              extends = [ "target" ];
              computation = { ... }: {
                extensions."target"."items" = [ "a" ];
              };
            };
        }
        [
          "app/target"
          "app/z"
          "app/a"
        ]
      )."app/target".value.items;
    expected = [
      "z"
      "a"
    ];
  };
}
