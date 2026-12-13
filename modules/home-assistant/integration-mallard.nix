{
  config,
  lib,
  pkgs,
  inputs,
  ...
}:
let
  cfg = config.hass.mallard;

  hass-mallard = pkgs.buildHomeAssistantComponent {
    owner = "charludo";
    domain = "mallard";
    inherit ((lib.importJSON "${inputs.hass-mallard}/custom_components/mallard/manifest.json")) version;
    src = inputs.hass-mallard;
  };
in
{
  imports = [ inputs.mallard.nixosModules.default ];

  options.hass.mallard = {
    enable = lib.mkEnableOption "mallard, resolving spoken music requests to library tracks";

    port = lib.mkOption {
      type = lib.types.port;
      default = 8000;
      description = "Port mallard listens on (localhost only)";
    };

    url = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "http://127.0.0.1:${toString cfg.port}";
      description = "mallard's local base URL";
    };
  };

  config = lib.mkIf cfg.enable {
    # hass-mallard sends Music Assistant's library; mallard keeps it for the sync.
    services.mallard = {
      enable = true;
      host = "127.0.0.1";
      inherit (cfg) port;
      enrichment.enable = true;
      sync = {
        enable = true;
        # Albums MusicBrainz has no release for (Swan Lake) get placed track by track.
        perTrackFallback = true;
        # What a sync fetches; mallard's default (null) is all of them.
        sources = [
          "artists"
          "genres"
          "genre-names"
          "composer-names"
          "source-names"
          "series"
          "animethemes"
          "places"
          "listenbrainz"
          "lyrics"
        ];
        # Japanese too, for the anime's titles: mallard's default is only the languages it speaks.
        languages = [
          "de"
          "en"
          "ja"
          "mul"
        ];
      };
    };

    services.home-assistant.customComponents = [ hass-mallard ];
    services.home-assistant.config.mallard = [
      {
        inherit (cfg) url;
        language = "de";
        # What mallard says about a track (the "what" and "who" sentences).
        # true = say it, false = don't, null = mallard's default (in brackets).
        options = {
          # What is played
          title = true; # the song, the piece, the work (true)
          movement = true; # which movement or part (true)
          movementTitle = true; # the movement's own title and tempo (true)
          set = false; # the set a piece is from: „aus 6 Lieder“ (false)
          key = null; # „in d-Moll“ (classical music)
          catalog = false; # „BWV 1059“, „Opus 35“ (classical music)
          source = true; # where it is from: „aus dem Film „Dune““ (true)
          composed = false; # „komponiert 1937“ (false)
          versions = null; # live, remaster, arrangement (live only)
          original = true; # whom a cover covers (true)
          album = null; # the album (classical music by no known composer)

          # Who
          artist = true; # a song's artist: „von Pink Floyd“ (true)
          composers = null; # (classical music and scores, not songs)
          lyricists = false; # (false)
          librettists = false; # (false)
          arrangers = false; # (false)
          conductor = false; # (classical music)
          ensembles = false; # orchestra, choir, band (a song's artist, classical music)
          soloists = null; # with their instruments (concertos, a song's artist)
          singers = null; # (a song's artist)
          members = false; # a band's members (false)
          featured = false; # (false)
          otherPerformers = false; # performers of no known part, accompanists (false)
          roles = false; # every performer by role (false)

          # Recording
          year = null; # year of the recording (live recordings)
          place = null; # „in Wien“ (live recordings)

          # How names and numbers are said
          translated = true; # names in German where known: „Die vier Jahreszeiten“ (true)
          romanised = true; # other scripts romanised: „Sanbanme no Kaze“ (false)
          shortNames = false; # surnames only: „unter Karajan“ (false)
          noAbbreviations = false; # „Bach-Werke-Verzeichnis“ instead of „BWV“ (false)
          arabicNumerals = true; # „Nummer 5“ instead of „No. V“ (true)
        };
      }
    ];
  };
}
