{ lib, use, ... }:
let
  # Evaluate a raw attrset against an option tree and return the whole evaluation result
  evalWithOption = # ... -> AttrSet | Module evaluation result
    {
      options, # AttrSet | Option tree, i.e. value part of the conventional `options = { ... }`
      location, # String | Pesudo filename for this temporary module evaluation
    }:
    value: # AttrSet | Raw value
    lib.evalModules {
      modules = lib.singleton {
        _file = location;
        inherit options;
        config = value;
      };
    };

  # Match a raw attrset against an option tree and return it if valid
  parseWithOption = # ... -> AttrSet | Valid value
    args: # AttrSet | Arguments of `evalWithOption`
    value: # AttrSet | Raw value
    (evalWithOption args value).config;
in
{
  inherit
    evalWithOption
    parseWithOption
    ;
}
