{ lib }:
rec {
  secret = value: {
    _tag = "secret";
    inherit value;
  };
  lambda = value: {
    _tag = "lambda";
    inherit value;
  };
  include = value: {
    _tag = "include";
    inherit value;
  };
  extend = value: {
    _tag = "extend";
    inherit value;
  };
  remove = value: {
    _tag = "remove";
    inherit value;
  };
  ordered = entries: { _ordered = entries; };

  # Keys stay bare only when YAML 1.1 cannot read them as anything but a string.
  key =
    k:
    if
      builtins.match "[A-Za-z_][A-Za-z0-9_.-]*" k != null
      && !(lib.elem (lib.toLower k) [
        "y"
        "n"
        "yes"
        "no"
        "on"
        "off"
        "true"
        "false"
        "null"
      ])
    then
      k
    else
      builtins.toJSON k;

  firstLine = value: lib.findFirst (l: l != "") "" (lib.splitString "\n" value);

  indent = n: lib.concatStrings (lib.genList (_: " ") n);

  entries =
    v:
    lib.filter (e: e.value != null) (
      v._ordered or (lib.mapAttrsToList (name: value: { inherit name value; }) v)
    );

  scalar =
    v:
    if lib.isFloat v && builtins.match "-?[0-9]+\\.[0-9]+" (builtins.toJSON v) == null then
      throw "yaml: float ${builtins.toJSON v} would not be read as a float"
    else
      builtins.toJSON v;

  inline =
    v:
    if lib.isList v then
      v == [ ]
    else if lib.isAttrs v then
      v ? _tag || entries v == [ ]
    else
      true;

  block =
    n: v:
    if lib.isAttrs v && v ? _tag then
      if v._tag == "lambda" then
        let
          first = firstLine v.value;
        in
        assert lib.assertMsg (
          builtins.match "[ \t].*" first == null
        ) "yaml.lambda: first line ${builtins.toJSON first} must not start with whitespace";
        [ (indent n + "!lambda |-") ] ++ map (l: indent (n + 2) + l) (lib.splitString "\n" v.value)
      else
        [ (indent n + "!${v._tag} ${v.value}") ]
    else if lib.isList v then
      if v == [ ] then
        [ (indent n + "[]") ]
      else
        lib.concatMap (item: splice n "- " item) (lib.filter (item: item != null) v)
    else if lib.isAttrs v then
      if entries v == [ ] then
        [ (indent n + "{}") ]
      else
        lib.concatMap (
          e:
          if inline e.value then
            splice n "${key e.name}: " e.value
          else
            [ (indent n + key e.name + ":") ] ++ block (n + 2) e.value
        ) (entries v)
    else
      [ (indent n + scalar v) ];

  # The lambda body is indented as yamlfmt does it.
  splice =
    n: prefix: v:
    lib.imap0 (
      i: l: if i == 0 then indent n + prefix + lib.removePrefix (indent (depth n v)) l else l
    ) (block (depth n v) v);
  depth = n: v: if inline v then n else n + 2;

  render = v: lib.concatMapStrings (l: l + "\n") (block 0 v);
}
