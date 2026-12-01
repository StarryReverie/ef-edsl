{ lib, use, ... }:
let
  pathSegmentRegex = "[A-Za-z0-9_\\-]+";

  # Parse a feature's path
  parsePurePath = # ... -> String | The valid path
    str: # String | The path string
    if str == "" then
      builtins.throw "path should not be empty"
    else
      builtins.deepSeq (lib.flip lib.lists.all (lib.strings.splitString "/" str) (
        segment:
        if segment == "" then
          builtins.throw "path '${str}' should not contain empty path segment"
        else if lib.strings.match pathSegmentRegex segment == null then
          builtins.throw "'${segment}' in path '${str}' is not a valid feature path segment, which should only contain alphabets, digits, underscores, and hyphens"
        else
          true
      )) str;

  # Parse a feature's relative path, extracting its path and reference anchor
  parseRelativePath = # ... -> { anchorType :: String, path :: String } | The valid path
    str: # String | The path string
    if lib.strings.hasPrefix "@root/" str then
      {
        anchorType = "root";
        path = parsePurePath (lib.strings.removePrefix "@root/" str);
      }
    else if lib.strings.hasPrefix "@sub/" str then
      {
        anchorType = "sub";
        path = parsePurePath (lib.strings.removePrefix "@sub/" str);
      }
    else if lib.strings.hasPrefix "@current/" str then
      {
        anchorType = "current";
        path = parsePurePath (lib.strings.removePrefix "@current/" str);
      }
    else
      {
        anchorType = "current";
        path = parsePurePath str;
      };

  # Resolve a relative parsed relative path to a absolute path with respect to current absolute path
  resolveRelativePath = # ... -> String | The relative path's corresponding canonical path
    currentPath: # String | The current absolute path
    relativePath: # { anchorType :: String, path :: String } | The relative path
    if relativePath.anchorType == "root" then
      relativePath.path
    else if relativePath.anchorType == "sub" then
      "${currentPath}/${relativePath.path}"
    else if relativePath.anchorType == "current" then
      let
        matched = lib.strings.match "(.*)/${pathSegmentRegex}" currentPath;
        currentScope = if matched != null then "${lib.lists.head matched}/" else "";
      in
      "${currentScope}${relativePath.path}"
    else
      builtins.throw "unreachable: encountered invalid relative path anchor type: '${relativePath.anchorType}'";
in
{
  inherit
    parsePurePath
    parseRelativePath
    resolveRelativePath
    ;
}
