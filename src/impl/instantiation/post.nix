{ lib, use, ... }:
let
  inherit (use "parser.options")
    parseWithOption
    ;
in
let
  # Given a computation result, validate its inner content using additional schemas
  validateComputationResult =
    {
      valueSchema, # AttrSet | Option declaration or tree of feature's output value
      extensionSchemas, # AttrSet | Option declaration or tree of other features' extensions used here
      featurePath, # AttrSet | Feature path from which this computation result comes
      pathResolution, # AttrSet | Mapping from relative feature paths to absolute ones
    }:
    computationResult: # AttrSet | Computation result passed outer schema validation
    let
      validValue =
        let
          # Make sure `parseWithOption` always receives an option tree rather a naked option.
          valueOptionTree = {
            value = valueSchema;
          };
          # Same shape with above.
          valueConfig = {
            value = computationResult.value;
          };

          result = parseWithOption {
            options = valueOptionTree;
            location = "<ef-computation:feature='${featurePath}',scope='value'>";
          } valueConfig;
        in
        result.value;

      validExtensions = lib.flip lib.attrsets.mapAttrs computationResult.extensions (
        otherFeatureRelativePath: otherExtensionAttrs:
        lib.flip lib.attrsets.mapAttrs otherExtensionAttrs (
          otherExtensionName: extensionContent:
          let
            otherFeatureExtensionSchemas =
              extensionSchemas.${otherFeatureRelativePath}
                or (builtins.throw "schemas for feature of relative path '${otherFeatureRelativePath}' don't exist or that feature is not declared in `extends`");
            otherFeaturePath = pathResolution.${otherFeatureRelativePath} or "<none>";
            otherExtensionSchema =
              otherFeatureExtensionSchemas.${otherExtensionName}
                or (builtins.throw "schema for extension '${otherExtensionName}' from '${otherFeatureRelativePath}' (resolved to '${otherFeaturePath}') doesn't exist");

            extensionOptionTree = {
              extension = otherExtensionSchema;
            };
            extensionConfig = {
              extension = extensionContent;
            };

            result = parseWithOption {
              options = extensionOptionTree;
              location = "<ef-computation:feature='${featurePath}',scope='extension',toRelative='${otherFeatureRelativePath}',to='${otherFeaturePath}',extension='${otherExtensionName}'>";
            } extensionConfig;
          in
          result.extension
        )
      );

      result = computationResult // {
        value = validValue;
        extensions = validExtensions;
      };
    in
    result;
in
{
  inherit
    validateComputationResult
    ;
}
