{ lib, use, ... }:
let
  inherit (use "scope.path")
    parsePurePath
    parseRelativePath
    resolveRelativePath
    ;
in
let
  # Convert a raw feature attrset to a feature scope, which is conceptually hierarchical but flat in
  # implementation. The conversion also resolves dependencies' canonical path for a feature.
  featuresToFlatScope = # ... -> AttrSet
    allFeatures: # AttrSet | All parsed feature definitions
    lib.flip lib.mapAttrs' allFeatures (
      path: feature:
      let
        pathResolution = lib.attrsets.genAttrs (
          (lib.map ({ path, ... }: path) feature.requires) ++ feature.extends
        ) (depPath: resolveRelativePath allFeatures path (parseRelativePath depPath));
      in
      lib.attrsets.nameValuePair (parsePurePath path) {
        definition = feature;
        inherit pathResolution;

        resolvedRequires = lib.lists.map (
          depPathDecl: depPathDecl // { path = pathResolution.${depPathDecl.path}; }
        ) feature.requires;

        resolvedExtends = lib.lists.map (depPath: pathResolution.${depPath}) feature.extends;
      }
    );
in
{
  inherit
    featuresToFlatScope
    ;
}
