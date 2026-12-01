{ lib, use, ... }:
let
  inherit (use "parser.options")
    parseWithOption
    ;
in
let
  # Collect a feature's required features' computation outputs
  collectRequisites = # ... -> AttrSet | Data to be passed as `requisites` to this feature
    {
      requiredFeaturePaths, # [String] | All required features' paths
    }:
    computedResults: # AttrSet | Previously computed features' results
    lib.attrsets.genAttrs requiredFeaturePaths (
      featurePath:
      let
        featureResult =
          computedResults.${featurePath}
            or (builtins.throw "unreachable: computation result of '${featurePath}' doesn't exist");
      in
      featureResult.value
    );

  # Collect a feature's extension data from other features without merging.
  collectRawExtensions = # ... -> AttrSet | Data to be passed as `extensions` to this feature
    {
      extendingFeaturePaths, # [String] | All paths of features that extend this feature
      currentFeaturePath, # String | This feature's path
      extensionNames, # [String] | This feature's all extension points' names
    }:
    computedResults: # AttrSet | Previously computed features' results
    let
      extractExtensionToOptionals =
        extensionName: otherFeaturePath:
        let
          featureResult =
            computedResults.${otherFeaturePath}
              or (builtins.throw "unreachable: computation result of '${otherFeaturePath}' doesn't exist");
          extensionsAttrs = featureResult.extensions;
        in
        if lib.attrsets.hasAttrByPath [ currentFeaturePath extensionName ] extensionsAttrs then
          lib.singleton {
            name = otherFeaturePath;
            value = extensionsAttrs.${currentFeaturePath}.${extensionName};
          }
        else
          [ ];
    in
    lib.attrsets.genAttrs extensionNames (
      extensionName:
      lib.pipe extendingFeaturePaths [
        (lib.lists.concatMap (extractExtensionToOptionals extensionName))
        lib.attrsets.listToAttrs
      ]
    );

  # Merge the extension data from other features for each extension point using Nix module merging
  mergeRawExtensions =
    {
      extensionSchemas, # AttrSet | Extension schemas of all extension points
      featurePath, # AttrSet | Feature path from which this computation result comes
    }:
    rawExtensions: # AttrSet | Extension data grouped by extension point and feature path
    lib.flip lib.attrsets.mapAttrs rawExtensions (
      extensionName: extensionValues:
      let
        extensionOptionTree = {
          extension =
            extensionSchemas.${extensionName}
              or (builtins.throw "unreachable: schema of extension '${extensionName}' doesn't exist");
        };
        extensionConfig = lib.mkMerge (
          lib.attrsets.mapAttrsToList (_: extensionValue: { extension = extensionValue; }) extensionValues
        );

        result = parseWithOption {
          options = extensionOptionTree;
          location = "<ef-computation-pre:feature='${featurePath}',scope='extensionMerging',extension='${extensionName}'>";
        } extensionConfig;
      in
      result.extension
    );
in
{
  inherit
    collectRawExtensions
    collectRequisites
    mergeRawExtensions
    ;
}
