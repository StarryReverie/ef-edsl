{ lib, extraArgs, ... }:
let
  inherit (extraArgs.useEf "scope.path")
    parsePurePath
    parseRelativePath
    resolveRelativePath
    ;

  throws = expr: !(builtins.tryEval (builtins.deepSeq expr true)).success;
in
{
  "valid pure paths are returned unchanged" = {
    expr = {
      single = parsePurePath "a";
      allowedCharacters = parsePurePath "valid_Name-123";
      nested = parsePurePath "a/b/c";
      numeric = parsePurePath "123";
      loneHyphen = parsePurePath "-";
    };
    expected = {
      single = "a";
      allowedCharacters = "valid_Name-123";
      nested = "a/b/c";
      numeric = "123";
      loneHyphen = "-";
    };
  };

  "invalid pure paths are rejected" = {
    expr = {
      empty = throws (parsePurePath "");
      onlySlash = throws (parsePurePath "/");
      trailingSlash = throws (parsePurePath "a/");
      leadingSlash = throws (parsePurePath "/a");
      emptySegment = throws (parsePurePath "a//b");
      space = throws (parsePurePath "bad name");
      dot = throws (parsePurePath "bad.name");
      parentTraversal = throws (parsePurePath "a/..");
      currentTraversal = throws (parsePurePath "a/./b");
      atSign = throws (parsePurePath "a@b");
      plusSign = throws (parsePurePath "a/b+c");
      nonAscii = throws (parsePurePath "中文");
    };
    expected = {
      empty = true;
      onlySlash = true;
      trailingSlash = true;
      leadingSlash = true;
      emptySegment = true;
      space = true;
      dot = true;
      parentTraversal = true;
      currentTraversal = true;
      atSign = true;
      plusSign = true;
      nonAscii = true;
    };
  };

  "an invalid pure path reports the offending segment" = {
    expr = parsePurePath "a/b c";
    expectedError = {
      type = "ThrownError";
      msg = "is not a valid feature path segment";
    };
  };

  "an empty pure path reports a dedicated error" = {
    expr = parsePurePath "";
    expectedError = {
      type = "ThrownError";
      msg = "path should not be empty";
    };
  };

  "an empty pure path segment reports a dedicated error" = {
    expr = parsePurePath "a//b";
    expectedError = {
      type = "ThrownError";
      msg = "should not contain empty path segment";
    };
  };

  "relative paths are parsed into anchors and paths" = {
    expr = {
      plain = parseRelativePath "foo";
      plainNested = parseRelativePath "a/b";
      root = parseRelativePath "@root/foo";
      rootNested = parseRelativePath "@root/a/b";
      sub = parseRelativePath "@sub/foo";
      subNested = parseRelativePath "@sub/a/b";
      current = parseRelativePath "@current/foo";
      currentNested = parseRelativePath "@current/a/b";
    };
    expected = {
      plain = {
        anchorType = "none";
        path = "foo";
      };
      plainNested = {
        anchorType = "none";
        path = "a/b";
      };
      root = {
        anchorType = "root";
        path = "foo";
      };
      rootNested = {
        anchorType = "root";
        path = "a/b";
      };
      sub = {
        anchorType = "sub";
        path = "foo";
      };
      subNested = {
        anchorType = "sub";
        path = "a/b";
      };
      current = {
        anchorType = "current";
        path = "foo";
      };
      currentNested = {
        anchorType = "current";
        path = "a/b";
      };
    };
  };

  "invalid relative paths are rejected" = {
    expr = {
      empty = throws (parseRelativePath "");
      plainSpace = throws (parseRelativePath "bad name");
      plainEmptySegment = throws (parseRelativePath "a//b");
      rootEmpty = throws (parseRelativePath "@root/");
      subEmpty = throws (parseRelativePath "@sub/");
      currentEmpty = throws (parseRelativePath "@current/");
      rootEmptySegment = throws (parseRelativePath "@root//x");
      rootNoSlash = throws (parseRelativePath "@root");
      unknownAnchor = throws (parseRelativePath "@other/x");
      uppercaseAnchor = throws (parseRelativePath "@ROOT/x");
      anchoredSpace = throws (parseRelativePath "@sub/bad name");
    };
    expected = {
      empty = true;
      plainSpace = true;
      plainEmptySegment = true;
      rootEmpty = true;
      subEmpty = true;
      currentEmpty = true;
      rootEmptySegment = true;
      rootNoSlash = true;
      unknownAnchor = true;
      uppercaseAnchor = true;
      anchoredSpace = true;
    };
  };

  "an invalid anchored relative path reports the offending segment" = {
    expr = parseRelativePath "@sub/bad name";
    expectedError = {
      type = "ThrownError";
      msg = "is not a valid feature path segment";
    };
  };

  "relative paths are resolved against the current path" = {
    expr = {
      currentLeaf = resolveRelativePath { } "a/b/c" {
        anchorType = "current";
        path = "d";
      };
      currentNested = resolveRelativePath { } "a/b/c" {
        anchorType = "current";
        path = "d/e";
      };
      currentSibling = resolveRelativePath { } "a/b" {
        anchorType = "current";
        path = "c";
      };
      currentFromRoot = resolveRelativePath { } "a" {
        anchorType = "current";
        path = "b";
      };
      currentFromRootNested = resolveRelativePath { } "a" {
        anchorType = "current";
        path = "b/c";
      };
      root = resolveRelativePath { } "a/b/c" {
        anchorType = "root";
        path = "d";
      };
      rootFromRoot = resolveRelativePath { } "a" {
        anchorType = "root";
        path = "d/e";
      };
      sub = resolveRelativePath { } "a/b" {
        anchorType = "sub";
        path = "c";
      };
      subNested = resolveRelativePath { } "a/b/c" {
        anchorType = "sub";
        path = "d";
      };
      subFromRoot = resolveRelativePath { } "a" {
        anchorType = "sub";
        path = "b/c";
      };
    };
    expected = {
      currentLeaf = "a/b/d";
      currentNested = "a/b/d/e";
      currentSibling = "a/c";
      currentFromRoot = "b";
      currentFromRootNested = "b/c";
      root = "d";
      rootFromRoot = "d/e";
      sub = "a/b/c";
      subNested = "a/b/c/d";
      subFromRoot = "a/b/c";
    };
  };

  "an invalid anchor type is rejected" = {
    expr = resolveRelativePath { } "a/b" {
      anchorType = "bogus";
      path = "c";
    };
    expectedError = {
      type = "ThrownError";
      msg = "unreachable";
    };
  };

  "unanchored paths search scopes from the current path outward" = {
    expr = {
      sibling = resolveRelativePath {
        "a/b/x" = true;
        "a/x" = true;
        "x" = true;
      } "a/b/c" (parseRelativePath "x");
      parent = resolveRelativePath {
        "a/x" = true;
        "x" = true;
      } "a/b/c" (parseRelativePath "x");
      root = resolveRelativePath {
        "x" = true;
      } "a/b/c" (parseRelativePath "x");
      nested = resolveRelativePath {
        "a/b/x/y" = true;
        "a/x/y" = true;
        "x/y" = true;
      } "a/b/c" (parseRelativePath "x/y");
      childIgnored = throws (
        resolveRelativePath {
          "a/b/c/x" = true;
        } "a/b/c" (parseRelativePath "x")
      );
      child = resolveRelativePath { } "a/b/c" (parseRelativePath "@sub/x");
      rootLevel = resolveRelativePath {
        "x" = true;
      } "a" (parseRelativePath "x");
    };
    expected = {
      sibling = "a/b/x";
      parent = "a/x";
      root = "x";
      nested = "a/b/x/y";
      childIgnored = true;
      child = "a/b/c/x";
      rootLevel = "x";
    };
  };

  "an unanchored path without a matching feature is rejected" = {
    expr = resolveRelativePath { } "a/b/c" (parseRelativePath "x");
    expectedError = {
      type = "ThrownError";
      msg = "cannot resolve relative feature path";
    };
  };

  "parsed relative paths resolve end to end" = {
    expr =
      let
        currentPath = "a/b/c";
        availablePaths = {
          "a/b/d" = true;
          "d" = true;
        };
        resolve = relative: resolveRelativePath availablePaths currentPath (parseRelativePath relative);
      in
      {
        root = resolve "@root/d";
        sub = resolve "@sub/d";
        current = resolve "@current/d";
        plain = resolve "d";
        rootFromRoot = resolveRelativePath { } "a" (parseRelativePath "@root/d/e");
        currentFromRoot = resolveRelativePath {
          "d" = true;
        } "a" (parseRelativePath "d");
      };
    expected = {
      root = "d";
      sub = "a/b/c/d";
      current = "a/b/d";
      plain = "a/b/d";
      rootFromRoot = "d/e";
      currentFromRoot = "d";
    };
  };
}
