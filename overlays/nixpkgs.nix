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

  home-assistant-custom-lovelace-modules = prev.home-assistant-custom-lovelace-modules // {
    custom-sidebar = prev.home-assistant-custom-lovelace-modules.custom-sidebar.overrideAttrs (old: {
      passthru = (old.passthru or { }) // {
        entrypoint = "custom-sidebar.js";
      };
    });
  };

  # The VTIMEZONE built from a Windows TZID shadowed the fast zoneinfo zone, which made every datetime conversion slow.
  pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
    (_: pyprev: {
      icalendar = pyprev.icalendar.overridePythonAttrs (old: {
        patches = (old.patches or [ ]) ++ [ ./patches/icalendar-prefer-known-timezone.patch ];
      });
    })
  ];
}
