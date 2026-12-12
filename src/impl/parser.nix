{ lib, use, ... }:
let
  inherit (use "parser.options")
    evalWithOption
    parseWithOption
    ;
  inherit (use "parser.options.computation")
    computationOption
    ;
  inherit (use "parser.options.feature")
    featureOption
    ;
in
let
  # Given a feature definition, check its schema and return it if valid
  parseFeatureDefinition = # ... -> AttrSet | Feature definition that satifies the schema
    {
      efLib, # AttrSet | Collection of utility functions to be passed to the feature
      extraArgs, # AttrSet | Extra arguments to be used by the feature
      featurePath, # String | Path of this feature
    }:
    featureDef: # AttrSet -> AttrSet | Target feature definition
    let
      featureArgs = {
        inherit lib efLib extraArgs;
      };
    in
    parseWithOption {
      options = featureOption;
      location = "<ef-feature:feature='${featurePath}'>";
    } (featureDef featureArgs);

  # Given a feature computation's result, check its schema and return it if valid
  parseFeatureComputation = # ... -> AttrSet | Valid computation result and raw extension definitions
    {
      featurePath, # String | Path of this feature
    }:
    computationResult: # AttrSet | Raw computation result
    let
      evaluated = evalWithOption {
        options = computationOption;
        location = "<ef-computation:feature='${featurePath}'>";
      } computationResult;
    in
    {
      inherit (evaluated) config;

      # Keep raw definitions rather than the merged value, so that module properties such as
      # `lib.mkBefore` and `lib.mkAfter` survive until extension merging.
      extensionDefinitions = evaluated.options.extensions.definitions;
    };
in
{
  inherit
    parseFeatureComputation
    parseFeatureDefinition
    ;
}
