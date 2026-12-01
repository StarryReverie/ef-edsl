{ lib, use, ... }:
let
  inherit (use "instantiation.post")
    validateComputationResult
    ;
  inherit (use "instantiation.pre")
    collectRawExtensions
    collectRequisites
    mergeRawExtensions
    ;
  inherit (use "parser")
    parseFeatureComputation
    ;
in
let
  # Run a feature's computation and validate its result
  instantiateFeature = # ... -> AttrSet
    {
      featurePath, # String | Path of this feature
      extensionSchemas, # AttrSet | Option declaration or tree of all features' extensions
      computedResults, # AttrSet | Previously computed features' results
      requiredFeaturePaths, # [String] | All required features' paths
      extendingFeaturePaths, # [String] | All paths of features that extend this feature
    }:
    feature: # AttrSet | Parsed feature definition
    let
      requisites = builtins.addErrorContext "while preparing requisites for feature '${featurePath}'" (
        collectRequisites {
          inherit requiredFeaturePaths;
        } computedResults
      );
      rawExtensions = builtins.addErrorContext "while preparing extensions for feature '${featurePath}'" (
        collectRawExtensions {
          extendingFeaturePaths = extendingFeaturePaths;
          currentFeaturePath = featurePath;
          extensionNames = lib.attrsets.attrNames feature.schemas.extensions;
        } computedResults
      );
      extensions =
        builtins.addErrorContext "while preparing merged extensions for feature '${featurePath}'"
          (
            mergeRawExtensions {
              extensionSchemas = feature.schemas.extensions;
              inherit featurePath;
            } rawExtensions
          );

      result =
        let
          rawResult = parseFeatureComputation {
            inherit featurePath;
          } (feature.computation { inherit requisites extensions rawExtensions; });

          filteredExtensionSchemas = lib.attrsets.genAttrs feature.extends (
            otherFeaturePath:
            extensionSchemas.${otherFeaturePath}
              or (builtins.throw "feature '${otherFeaturePath}' extended by the current feature '${featurePath}' doesn't exist")
          );
        in
        builtins.addErrorContext "while evaluating computation of feature '${featurePath}'" (
          validateComputationResult {
            valueSchema = feature.schemas.value;
            extensionSchemas = filteredExtensionSchemas;
            inherit featurePath;
          } rawResult
        );
    in
    result;
in
{
  inherit
    instantiateFeature
    ;
}
