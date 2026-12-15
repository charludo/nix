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
                  | awk '{ printf "%d", $1 * 1000 }' > $out
              ''
          )
        )
      );

  # Mirrors hass-custom-integrations' `ha_reconciler.slugify()` (Home Assistant's
  # `slugify`); keep them in sync.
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

  subEntityDomains = {
    binary_sensor = "binary_sensor";
    diagnostic = "sensor";
    light = "light";
    number = "number";
    select = "select";
    sensor = "sensor";
    switch = "switch";
  };

  registriesByDomain = devices: {
    input_boolean = devices.input_booleans;
    input_number = devices.input_numbers;
    media_player = devices.media_players;
    vacuum = devices.vacuums;
    fan = devices.fans;
    image = devices.images;
    sun = devices.suns;
    weather = devices.weathers;
    sensor = devices.sensors;
  };

  mkEntityListOption =
    description:
    lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      inherit description;
    };

  mkAreaOption = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "HA area this entity belongs to";
  };

  storageFileRule =
    pkgs: configDir:
    {
      key,
      version,
      minor_version,
      data,
    }:
    "L+ ${configDir}/.storage/${key} - - - - ${
      pkgs.writeText key (
        builtins.toJSON {
          inherit
            key
            version
            minor_version
            data
            ;
        }
      )
    }";
}
