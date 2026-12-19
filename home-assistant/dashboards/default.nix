{ pkgs, ... }:
let
  roundedTheme = import ./theme.nix { };
  themesDir = pkgs.runCommand "ha-themes" { } ''
    mkdir -p $out
    cp ${(pkgs.formats.yaml { }).generate "Rounded.yaml" { Rounded = roundedTheme; }} $out/Rounded.yaml
  '';
in
{
  imports = [
    ./areas.nix
    ./home
    ./stromverbrauch.nix
    ./sensoren.nix
    ./wetter.nix
    ./garten.nix
  ];

  hass.sidebar = [
    { item = "Home"; }
    { item = "Garten"; }
    {
      item = "Wetter";
      divider = true;
    }
    { item = "Sensoren"; }
    { item = "Stromverbrauch"; }
    {
      item = "Räume";
      divider = true;
    }
    { item = "Music Assistant"; }
    {
      item = "Map";
      divider = true;
    }
    { item = "Calendar"; }
    { item = "To-do lists"; }
    { item = "Labels"; }
    {
      item = "Logbook";
      hide = true;
    }
    {
      item = "History";
      hide = true;
    }
    {
      item = "Energy";
      hide = true;
    }
    {
      item = "Media";
      hide = true;
    }
    {
      item = "Overview";
      hide = true;
    }
  ];

  services.home-assistant = {
    customLovelaceModules =
      with pkgs.home-assistant-custom-lovelace-modules;
      with pkgs.ours.home-assistant.custom-lovelace-modules;
      [
        auto-entities
        button-card
        custom-sidebar
        mini-graph-card
        mushroom
        plotly-chart-card
        simple-swipe-card
        lg-webos-remote-control
        my-cards # bundles my-slider-v2
        xiaomi-vacuum-map-card
        layout-card
        windrose-card
        config-template-card
        google-fonts-quicksand
      ];

    # Successor of card-mod; serves its own frontend script and reads the
    # existing `card_mod:` / `card-mod-*` keys.
    customComponents = [ pkgs.home-assistant-custom-components.uix ];

    config.frontend = {
      themes = "!include_dir_merge_named ${themesDir}";
      extra_module_url = [
        "/local/nixos-lovelace-modules/custom-sidebar-plugin-public.js?${pkgs.home-assistant-custom-lovelace-modules.custom-sidebar.version}"
      ];
    };
  };
}
