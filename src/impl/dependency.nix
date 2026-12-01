{ lib, use, ... }:
let
  # Resolve a dependency graph from enabled feature paths
  makeDependencyGraph =
    flatFeatureScope: # AttrSet | All features' definitions and metadata in a flat scope
    explicitlyEnabledFeaturePaths: # [String] | All explicitly enabled features' paths
    let
      enabledFeaturePaths = calcDependencyClosure flatFeatureScope explicitlyEnabledFeaturePaths;

      graphExpr = lib.attrsets.genAttrs enabledFeaturePaths (featurePath: {
        required = extractRequires flatFeatureScope.${featurePath};
        extendedBy = extractExtendedBy flatFeatureScope enabledFeaturePaths featurePath;
      });
      graph = deepEvaluate (
        lib.lists.foldr (validator: res: validator res) graphExpr [
          (withEnableDeclarationValidation flatFeatureScope explicitlyEnabledFeaturePaths)
          (withRequiresDeclarationValidation flatFeatureScope explicitlyEnabledFeaturePaths)
          (withExtendsDeclarationValidation flatFeatureScope)
        ]
      );

      maybeCycle = findCycle (lib.attrsets.mapAttrs (_: v: v.required ++ v.extendedBy) graph);
      result =
        if maybeCycle == null then
          graph
        else
          builtins.throw "encountered cyclic dependency path ${
            lib.strings.concatMapStringsSep " -> " (featurePath: "'${featurePath}'") maybeCycle
          }";
    in
    result;

  # Check explicitly enabled features
  withEnableDeclarationValidation = # ... -> Any -> Any | Wrap any value after forcing validation
    flatFeatureScope: # AttrSet | All features' definitions and metadata in a flat scope
    explicitlyEnabledFeaturePaths: # [String] | All explicitly enabled features' paths
    builtins.deepSeq (
      lib.flip lib.lists.all explicitlyEnabledFeaturePaths (
        featurePath:
        if lib.attrsets.hasAttr featurePath flatFeatureScope then
          true
        else
          builtins.throw "explicitly enabled feature '${featurePath}' doesn't exist"
      )
    );

  # Check `requires` declaration in all features
  withRequiresDeclarationValidation = # ... -> Any -> Any | Wrap any value after forcing validation
    flatFeatureScope: # AttrSet | All features' definitions and metadata in a flat scope
    explicitlyEnabledFeaturePaths: # [String] | All explicitly enabled features' paths
    let
      explicitPathSet = lib.attrsets.genAttrs explicitlyEnabledFeaturePaths (_: true);
    in
    builtins.deepSeq (
      lib.flip lib.attrsets.mapAttrs flatFeatureScope (
        featurePath: featureContext:
        lib.flip lib.lists.all featureContext.definition.requires (
          { isExplicit, ... }@declaration:
          let
            requiredRelativePath = declaration.path;
            requiredPath = featureContext.pathResolution.${requiredRelativePath};
          in
          if featurePath == requiredPath then
            builtins.throw "feature '${featurePath}' can't depend on itself (via ${requiredRelativePath})"
          else if !(lib.attrsets.hasAttr requiredPath flatFeatureScope) then
            builtins.throw "feature '${featurePath}' depends on non-existent feature '${requiredRelativePath}' (resolved to '${requiredPath}')"
          else if
            (lib.attrsets.hasAttr featurePath explicitPathSet)
            && isExplicit
            && !(lib.attrsets.hasAttr requiredPath explicitPathSet)
          then
            builtins.throw "feature '${featurePath}' is enabled explicitly and requires feature '${requiredRelativePath}' (resolved to '${requiredPath}') to be enabled explicitly as well, but '${requiredPath} is not"
          else
            true
        )
      )
    );

  # Check `extends` declaration in all features
  withExtendsDeclarationValidation = # ... -> Any -> Any | Wrap any value after forcing validation
    flatFeatureScope: # AttrSet | All features' definitions and metadata in a flat scope
    builtins.deepSeq (
      lib.flip lib.attrsets.mapAttrs flatFeatureScope (
        featurePath: featureContext:
        lib.flip lib.lists.all featureContext.definition.extends (
          extendedRelativePath:
          let
            extendedPath = featureContext.pathResolution.${extendedRelativePath};
          in
          if featurePath == extendedPath then
            builtins.throw "feature '${featurePath}' can't extend itself (via ${extendedRelativePath})"
          else if !(lib.attrsets.hasAttr extendedPath flatFeatureScope) then
            builtins.throw "feature '${featurePath}' extends non-existent feature '${extendedRelativePath}' (resolved to '${extendedPath}')"
          else
            true
        )
      )
    );

  # Calculate dependency closure
  calcDependencyClosure = # ... -> [String] | All enabled features
    flatFeatureScope: # AttrSet | All features' definitions and metadata in a flat scope
    explicitlyEnabledFeaturePaths: # [String] | All explicitly enabled features' paths
    let
      toNode = path: { key = path; };
      fromNode = { key, ... }: key;

      rawResult = builtins.genericClosure {
        startSet = lib.lists.map toNode explicitlyEnabledFeaturePaths;
        operator =
          node:
          let
            path = fromNode node;
            nextNodes = extractRequires flatFeatureScope.${path};
          in
          deepEvaluate (lib.lists.map toNode nextNodes);
      };
      result = lib.lists.map fromNode rawResult;
    in
    result;

  # Extract a deduplicated `requires` list from a feature definition
  extractRequires = # ... | All required features' paths
    featureContext: # AttrSet | The target feature context
    lib.lists.naturalSort (
      nubStrings (lib.lists.map ({ path, ... }: path) featureContext.resolvedRequires)
    );

  extractExtendedBy =
    allFeatures: # AttrSet | All parsed features definition
    enabledFeaturePaths: # [String] | All enabled features' paths
    featurePath: # String | Path of the current feature
    lib.lists.naturalSort (
      lib.lists.filter (
        otherFeaturePath: lib.lists.elem featurePath allFeatures.${otherFeaturePath}.resolvedExtends
      ) enabledFeaturePaths
    );

  # Deduplicate a list of strings. The ordering is not guaranteed to be preserved
  nubStrings = # ... -> [String]
    strings: # [String] | The input string list
    lib.attrsets.attrNames (lib.genAttrs strings (_: true));

  # Deeply force a thunk
  deepEvaluate = # ... -> Any | Forced value
    x: # Any | Maybe a thunk
    builtins.deepSeq x x;

  # Find any cycle in a directed graph.
  findCycle = # ... -> Nullable [String] | Path of a cycle or null
    graph: # AttrSet | Graph represented as adjacent list
    let
      before = to: from: lib.lists.elem to graph.${from};
      toposortResult = lib.lists.toposort before (lib.attrsets.attrNames graph);
    in
    if lib.attrsets.hasAttr "cycle" toposortResult then
      let
        loop = lib.lists.head toposortResult.loops;
        index = lib.lists.findFirstIndex (featurePath: featurePath == loop) null toposortResult.cycle;
        cyclePath = (lib.lists.drop index toposortResult.cycle) ++ [ loop ];
      in
      cyclePath
    else
      null;
in
{
  inherit
    makeDependencyGraph
    ;
}
