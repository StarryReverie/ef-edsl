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
in
let
  runFeatures = # ... -> AttrSet | Computation result of all features
    {
      enabledFeatures, # [String] | All explicitly enabled features' paths
      extraArgs ? { }, # AttrSet | Extra arguments to pass to features
    }:
    allRawFeatures: # AttrSet | All parsed feature definitions
    let
      allPathsValid = lib.lists.all (
        path:
        if builtins.match "[A-Za-z0-9_\\-]+" path != null then
          true
        else
          builtins.throw "'${path}' is not a valid feature path, only alphabets, digits, underscores, and hyphens are valid characters"
      ) (lib.attrsets.attrNames allRawFeatures);

      allFeatures = lib.attrsets.mapAttrs (
        path: rawFeature:
        parseFeatureDefinition {
          inherit efLib;
          inherit extraArgs;
          featurePath = path;
        } rawFeature
      ) allRawFeatures;

      result = runFeatureComputations {
        explicitlyEnabledFeaturePaths = enabledFeatures;
      } allFeatures;
    in
    builtins.deepSeq allPathsValid result;

  # Run each feature's computation in toposort order of dependency graph
  runFeatureComputations = # ... -> AttrSet | Computation result of all features
    {
      explicitlyEnabledFeaturePaths, # [String] | All explicitly enabled features' paths
    }:
    allFeatures: # AttrSet | All parsed feature definitions
    let
      graph = makeDependencyGraph allFeatures explicitlyEnabledFeaturePaths;

      extensionSchemas = lib.attrsets.mapAttrs (_: feature: feature.schemas.extensions) allFeatures;

      result = lib.attrsets.mapAttrs (
        featurePath: featureNode:
        instantiateFeature {
          inherit featurePath;
          inherit extensionSchemas;
          computedResults = result;
          requiredFeaturePaths = featureNode.required;
          extendingFeaturePaths = featureNode.extendedBy;
        } allFeatures.${featurePath}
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
