{ lib, use, ... }:
let
  inherit (use "parser.options")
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
  parseFeatureComputation = # ... -> AttrSet | Valid computation result
    {
      featurePath, # String | Path of this feature
    }:
    computationResult: # AttrSet | Raw computation result
    parseWithOption {
      options = computationOption;
      location = "<ef-computation:feature='${featurePath}'>";
    } computationResult;
in
{
  inherit
    parseFeatureComputation
    parseFeatureDefinition
    ;
}
