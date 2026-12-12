{ lib, use, ... }:
let
  inherit (use "instantiation.post")
    validateComputationResult
    ;
  inherit (use "instantiation.pre")
    collectExtensionDefinitions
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
    featureContext: # AttrSet | The feature context
    let
      requisites = prepareRequisitesArgs {
        inherit featurePath requiredFeaturePaths;
      } featureContext computedResults;

      extensionsRes = prepareExtensionsArgs {
        inherit featurePath extendingFeaturePaths;
      } featureContext computedResults;
      inherit (extensionsRes) extensions rawExtensions;

      result =
        let
          parsedComputation = parseFeatureComputation {
            inherit featurePath;
          } (featureContext.definition.computation { inherit requisites extensions rawExtensions; });

          # Make schema attrset keyed by relative path
          filteredExtensionSchemas = lib.attrsets.genAttrs featureContext.definition.extends (
            otherFeatureRelativePath:
            let
              otherFeaturePath = featureContext.pathResolution.${otherFeatureRelativePath};
            in
            extensionSchemas.${otherFeaturePath}
              or (builtins.throw "feature '${otherFeatureRelativePath}' (resolved to '${otherFeaturePath}') extended by the current feature '${featurePath}' doesn't exist")
          );

          validResult = validateComputationResult {
            valueSchema = featureContext.definition.schemas.value;
            extensionSchemas = filteredExtensionSchemas;
            inherit featurePath;
            inherit (featureContext) pathResolution;
          } parsedComputation.config;

          # The extension data is keyed by relative path. Convert to absolute.
          resolveExtensionTarget = lib.attrsets.mapAttrs' (
            otherFeatureRelativePath:
            lib.attrsets.nameValuePair (featureContext.pathResolution.${otherFeatureRelativePath})
          );

          transformedResult = validResult // {
            extensions = resolveExtensionTarget validResult.extensions;
            extensionDefinitions = lib.lists.map resolveExtensionTarget parsedComputation.extensionDefinitions;
          };
        in
        builtins.addErrorContext "while evaluating computation of feature '${featurePath}'" transformedResult;
    in
    result;

  # Collect the current feature's required features' computation values, which can be retrieved by
  # relative path used in the current feature's `requires` declaration
  prepareRequisitesArgs =
    {
      featurePath, # String | Path of this feature
      requiredFeaturePaths, # [String] | All required features' paths
    }:
    featureContext: # AttrSet | The feature context
    computedResults: # AttrSet | Previously computed features' results
    let
      absoluteRequisites =
        builtins.addErrorContext "while preparing requisites for feature '${featurePath}'"
          (
            collectRequisites {
              inherit requiredFeaturePaths;
            } computedResults
          );

      result =
        lib.attrsets.genAttrs (lib.lists.map ({ path, ... }: path) featureContext.definition.requires)
          (
            otherFeatureRelativePath:
            let
              otherFeaturePath = featureContext.pathResolution.${otherFeatureRelativePath};
            in
            absoluteRequisites.${otherFeaturePath}
          );
    in
    result;

  # Collect all other features' extension values to the current feature
  prepareExtensionsArgs =
    {
      featurePath, # String | Path of this feature
      extendingFeaturePaths, # [String] | All paths of features that extend this feature
    }:
    featureContext: # AttrSet | The feature context
    computedResults: # AttrSet | Previously computed features' results
    let
      rawExtensions = builtins.addErrorContext "while preparing extensions for feature '${featurePath}'" (
        collectRawExtensions {
          extendingFeaturePaths = extendingFeaturePaths;
          currentFeaturePath = featurePath;
          extensionNames = lib.attrsets.attrNames featureContext.definition.schemas.extensions;
        } computedResults
      );

      extensionDefinitions =
        builtins.addErrorContext "while preparing extension definitions for feature '${featurePath}'"
          (
            collectExtensionDefinitions {
              extendingFeaturePaths = extendingFeaturePaths;
              currentFeaturePath = featurePath;
              extensionNames = lib.attrsets.attrNames featureContext.definition.schemas.extensions;
            } computedResults
          );

      extensions =
        builtins.addErrorContext "while preparing merged extensions for feature '${featurePath}'"
          (
            mergeRawExtensions {
              extensionSchemas = featureContext.definition.schemas.extensions;
              inherit featurePath;
            } extensionDefinitions
          );
    in
    {
      inherit rawExtensions extensions;
    };
in
{
  inherit
    instantiateFeature
    ;
}
