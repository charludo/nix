_: prev: {
  # NZBGet scripts require python
  nzbget = prev.nzbget.overrideAttrs (old: {
    buildInputs = old.buildInputs ++ [ prev.python313 ];
  });

  # The mobile app needs the "-app" builds of backend and web. Upstream publishes no git tags for them, only the feature/app branch.
  wanderer = prev.wanderer.overrideAttrs (old: {
    version = "0.21.2-app-unstable-2026-10-30";
    src = prev.fetchFromGitHub {
      owner = "open-wanderer";
      repo = "wanderer";
      rev = "f07d0f01616c3c444ea4b19a237a3c7499a918e8";
      hash = "sha256-jQoKaIZcXvnSCFxiAzY43CRks84ZJtVZWZyfvhoMjUI=";
    };
    doCheck = false; # very expensive tests, idc
    passthru = old.passthru // {
      web = old.passthru.web.overrideAttrs (webOld: {
        # npmDepsHash is a builder argument, so only replacing npmDeps itself changes the fetched dependencies
        npmDeps = prev.fetchNpmDeps {
          inherit (webOld) src sourceRoot postPatch;
          name = "${webOld.pname}-${webOld.version}-npm-deps";
          hash = "sha256-4fbtL6OPpcjnBNU4vkCaoA9SJiKVfM6LSsK60V17Me4=";
          fetcherVersion = 2;
        };
      });
    };
  });

  # MA's stock Jellyfin provider never reads Jellyfin's Genres field.
  music-assistant = prev.music-assistant.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./patches/music-assistant-jellyfin-genres.patch ];
    disabledTests = (old.disabledTests or [ ]) ++ [
      "test_parse_albums"
      "test_parse_tracks"
    ];
    pytestFlagsArray = (old.pytestFlagsArray or [ ]) ++ [ "--snapshot-warn-unused" ];
  });
  home-assistant-custom-lovelace-modules = prev.home-assistant-custom-lovelace-modules // {
    custom-sidebar = prev.home-assistant-custom-lovelace-modules.custom-sidebar.overrideAttrs (old: {
      passthru = (old.passthru or { }) // {
        entrypoint = "custom-sidebar.js";
      };
    });

    # nixpkgs only rewrites the HACS asset path in radar-toolbar.ts; the marker
    # icons, colour bars and preview image are still looked up under
    # /local/community/. buildEnv puts every file of the package into
    # /local/nixos-lovelace-modules/, so rewrite the path everywhere.
    #
    #
    # Redirecting the card's DWD endpoint is deliberately NOT done here: that
    # needs a value from NixOS config, which an overlay cannot see. See
    # hass.weatherRadar.wmsBaseUrl.
    weather-radar-card =
      prev.home-assistant-custom-lovelace-modules.weather-radar-card.overrideAttrs
        (_old: {
          postPatch = ''
            grep -rlF "/local/community/weather-radar-card/" src \
              | xargs sed -i "s|/local/community/weather-radar-card/|/local/nixos-lovelace-modules/|g"
          '';
        });
  };

  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (_: pyprev: {
      aiojellyfin = pyprev.aiojellyfin.overrideAttrs (a: {
        patches = (a.patches or [ ]) ++ [ ./patches/aiojellyfin-genres-field.patch ];
      });
      pyopen-wakeword = pyprev.pyopen-wakeword.overridePythonAttrs (_: {
        doCheck = false;
      });
    })
  ];
}
