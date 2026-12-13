{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.hass.localizedForecast;

  measurements = [
    "temperature"
    "dew_point"
    "humidity"
    "pressure"
    "precipitation"
    "wind_speed"
    "wind_gust_speed"
    "wind_bearing"
    "uv_index"
  ];
in
{
  options.hass.localizedForecast = lib.mkOption {
    default = [ ];
    description = "Localized Forecast entries, written as `localized_forecast` YAML and imported at every start";
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          name = lib.mkOption {
            type = lib.types.str;
            description = "Entry name, unique; its slug is the entry's ID";
          };
          latitude = lib.mkOption {
            type = lib.types.nullOr lib.types.float;
            default = null;
            description = "Latitude of the entry's location, null for the Home Assistant home";
          };
          longitude = lib.mkOption {
            type = lib.types.nullOr lib.types.float;
            default = null;
            description = "Longitude of the entry's location, null for the Home Assistant home";
          };
          sensors = lib.mkOption {
            type = lib.types.submodule {
              options = lib.genAttrs measurements (
                measurement:
                lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "`sensor` entity_id that observes ${measurement} at the location";
                }
              );
            };
            default = { };
            description = "Observing sensors per measurement";
          };
          weatherEntities = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            description = "`weather` entity_ids used as forecast sources";
          };
          openMeteoModels = lib.mkOption {
            type = lib.types.listOf lib.types.str;
            default = [ ];
            example = [
              "icon_d2"
              "ecmwf_ifs025"
            ];
            description = "Open-Meteo model IDs used as forecast sources";
          };
          windowWeeks = lib.mkOption {
            type = lib.types.ints.between 2 52;
            default = 12;
            description = "Weeks of history the sources are scored on";
          };
          halfLifeWeeks = lib.mkOption {
            type = lib.types.numbers.between 0 52;
            default = 4;
            description = "Half-life in weeks of a week's weight in the score";
          };
          stationCorrection = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Correct the forecasts by the station's observed bias";
          };
          showInSidebar = lib.mkOption {
            type = lib.types.bool;
            default = false;
            description = "Show the entry's panel in the sidebar";
          };
          backfill = lib.mkOption {
            type = lib.types.bool;
            default = true;
            description = "Score the Open-Meteo sources on archived runs right after setup";
          };
        };
      }
    );
  };

  config = lib.mkIf (cfg != [ ]) {
    services.home-assistant.customComponents = [ pkgs.ours.hass-localized-forecast ];

    services.home-assistant.config.localized_forecast = map (
      entry:
      {
        inherit (entry) name;
        sensors = lib.filterAttrs (_: v: v != null) entry.sensors;
        weather_entities = entry.weatherEntities;
        open_meteo_models = entry.openMeteoModels;
        window_weeks = entry.windowWeeks;
        half_life_weeks = entry.halfLifeWeeks;
        station_correction = entry.stationCorrection;
        show_in_sidebar = entry.showInSidebar;
        inherit (entry) backfill;
      }
      // lib.optionalAttrs (entry.latitude != null) { inherit (entry) latitude; }
      // lib.optionalAttrs (entry.longitude != null) { inherit (entry) longitude; }
    ) cfg;
  };
}
