{ lib, use, ... }:
let
  # Load features from a directory recursively
  loadFeatures = # ... -> AttrSet | All features with their paths
    dir: # Path | The root directory of all features
    loadFeaturesImpl dir [ ];

  # Load features from a directory recursively
  loadFeaturesImpl = # ... -> AttrSet | All features with their paths
    dir: # Path | The root directory of all features
    pathPrefix: # [String] | Path components of the current directory
    let
      entries = builtins.readDir dir;

      leafEntries =
        (lib.pipe entries [
          (lib.attrsets.filterAttrs (
            fileName: type:
            type == "regular" && lib.strings.hasSuffix ".nix" fileName && fileName != "default.nix"
          ))
          (lib.attrsets.mapAttrs' (
            fileName: _: {
              name = lib.strings.concatStringsSep "/" (
                pathPrefix ++ [ (lib.strings.removeSuffix ".nix" fileName) ]
              );
              value = import (dir + /${fileName});
            }
          ))
        ])
        // (lib.pipe entries [
          (lib.attrsets.filterAttrs (
            fileName: type: type == "directory" && builtins.pathExists (dir + /${fileName}/default.nix)
          ))
          (lib.attrsets.mapAttrs' (
            dirName: _: {
              name = lib.strings.concatStringsSep "/" (pathPrefix ++ [ dirName ]);
              value = import (dir + /${dirName}/default.nix);
            }
          ))
        ]);

      childrenEntries = lib.pipe entries [
        (lib.attrsets.filterAttrs (_: type: type == "directory"))
        (lib.attrsets.concatMapAttrs (
          dirName: _: loadFeaturesImpl (dir + /${dirName}) (pathPrefix ++ [ dirName ])
        ))
      ];
    in
    childrenEntries // leafEntries;
in
{
  inherit
    loadFeatures
    ;
}
