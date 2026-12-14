{ lib }:
rec {
  # Measured with ffprobe at evaluation time (import from derivation).
  soundDurationMs =
    pkgs: path:
    if path == null then
      0
    else
      lib.toInt (
        lib.strings.removeSuffix "\n" (
          builtins.readFile (
            pkgs.runCommand "chime-duration-${baseNameOf path}"
              {
                nativeBuildInputs = [ pkgs.ffmpeg-headless ];
              }
              ''
                ffprobe -v error -show_entries format=duration -of csv=p=0 ${path} \
                  | awk '{ printf "%d", $1 * 1000 - 50 }' > $out
              ''
          )
        )
      );

  # Mirrors hass-custom-integrations' `ha_reconciler.slugify()`, which is
  # Home Assistant's `slugify`: umlauts transliterated, lowercased, runs of
  # non-[a-z0-9] become one "_", stripped of leading and trailing "_".
  mkSlug =
    name:
    let
      transliterated =
        lib.replaceStrings
          [
            "ä"
            "ö"
            "ü"
            "Ä"
            "Ö"
            "Ü"
            "ß"
          ]
          [
            "a"
            "o"
            "u"
            "a"
            "o"
            "u"
            "ss"
          ]
          name;
      lowered = lib.toLower transliterated;
      pieces = builtins.filter (p: builtins.isString p && p != "") (builtins.split "[^a-z0-9]+" lowered);
    in
    lib.concatStringsSep "_" pieces;

  # CamelCase version of `mkSlug` for places (intent names, etc.) that
  # use no underscores and want each piece capitalised.
  mkTitleSlug =
    name:
    lib.concatMapStrings (
      p: if p == "" then "" else (lib.toUpper (builtins.substring 0 1 p)) + (builtins.substring 1 (-1) p)
    ) (lib.splitString "_" (mkSlug name));
}
