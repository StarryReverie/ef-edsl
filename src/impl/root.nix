{ lib, use, ... }:
let
  inherit (use "dependency")
    makeDependencyGraph
    ;
  inherit (use "dsl")
    efLib
    ;
  inherit (use "instantiation")
    instantiateFeature
    ;
  inherit (use "parser")
    parseFeatureDefinition
    ;
  inherit (use "scope")
    featuresToFlatScope
    ;
in
let
  runFeatures = # ... -> AttrSet | Computation result of all features
    {
      enabledFeatures, # [String] | All explicitly enabled features' paths
      extraArgs ? { }, # AttrSet | Extra arguments to pass to features
    }:
    allRawFeatures: # AttrSet | All parsed feature definitions
    let
      allFeatures = lib.attrsets.mapAttrs (
        path: rawFeature:
        parseFeatureDefinition {
          inherit efLib;
          inherit extraArgs;
          featurePath = path;
        } rawFeature
      ) allRawFeatures;

      flatFeatureScope = featuresToFlatScope allFeatures;

      result = runFeatureComputations {
        explicitlyEnabledFeaturePaths = enabledFeatures;
      } flatFeatureScope;
    in
    result;

  # Run each feature's computation in toposort order of dependency graph
  runFeatureComputations = # ... -> AttrSet | Computation result of all features
    {
      explicitlyEnabledFeaturePaths, # [String] | All explicitly enabled features' paths
    }:
    flatFeatureScope: # AttrSet | All features' definitions and metadata in a flat scope
    let
      graph = makeDependencyGraph flatFeatureScope explicitlyEnabledFeaturePaths;

      extensionSchemas = lib.attrsets.mapAttrs (
        _: featureContext: featureContext.definition.schemas.extensions
      ) flatFeatureScope;

      result = lib.attrsets.mapAttrs (
        featurePath: featureNode:
        instantiateFeature {
          inherit featurePath;
          inherit extensionSchemas;
          computedResults = result;
          requiredFeaturePaths = featureNode.required;
          extendingFeaturePaths = featureNode.extendedBy;
        } flatFeatureScope.${featurePath}
      ) graph;
    in
    {
      inherit result;
      internal = {
        inherit graph;
      };
    };

  # If the effects are Nix modules, add more metadata to them and merge each kind of modules to a
  # single module. Applying this function to non Nix modules is undefined.
  effectsToNixModules =
    runResult: # AttrSet | Result of `runFeatures`
    let
      effectKindSet = lib.attrsets.mergeAttrsList (
        lib.mapAttrsToList (_: result: lib.attrsets.mapAttrs (_: _: true) result.effects) runResult.result
      );

      addFeatureTag =
        featurePath: effectKind:
        lib.modules.setDefaultModuleLocation "<ef-computation:feature='${featurePath}',scope='effect',kind='${effectKind}'>";

      taggedEffects = lib.attrsets.mapAttrsToList (
        featurePath: result:
        lib.attrsets.mapAttrs (effectKind: addFeatureTag featurePath effectKind) result.effects
      ) runResult.result;

      mergedEffects = lib.attrsets.mapAttrs (effectKind: _: {
        imports = lib.attrsets.catAttrs effectKind taggedEffects;
      }) effectKindSet;
    in
    mergedEffects;
in
{
  inherit
    runFeatures
    effectsToNixModules
    ;
}
