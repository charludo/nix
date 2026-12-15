{
  config,
  inputs,
  pkgs,
  private-settings,
  ...
}:
let
  e = config.hass.entities;
  a = config.hass.areaNames;
in
{
  imports = [ inputs.dwd-proxy.nixosModules.default ];

  hass.openweathermap.enable = true;

  hass.localizedForecast = [
    {
      name = "Zuhause";
      sensors = {
        temperature = e.sensor.wetterstation.temperature;
        humidity = e.sensor.wetterstation.humidity;
        pressure = e.sensor.wetterstation.pressure;
        precipitation = e.sensor.wetterstation.precipitation;
        wind_speed = e.sensor.wetterstation.wind_speed;
        wind_gust_speed = e.sensor.wetterstation.gust_speed;
        wind_bearing = e.sensor.wetterstation.wind_direction;
        uv_index = e.sensor.wetterstation.uv_index;
      };
      weatherEntities = [ e.weather.openweathermap ];
      openMeteoModels = [
        "icon_d2"
        "icon_eu"
        "icon_global"
        "ecmwf_ifs025"
        "ecmwf_aifs025_single"
        "gfs_global"
        "ukmo_global_deterministic_10km"
        "meteofrance_arome_france_hd"
        "knmi_harmonie_arome_europe"
      ];
    }
  ];

  hass.weatherRadar = {
    enable = true;
    wmsBaseUrl = "https://map-cache.${private-settings.domains.home}";
  };

  hass.devices = {
    weathers = {
      openweathermap = { };
      zuhause_forecast = { };
    };

    sensors = {
      rain_rate.area = a.terrasse;
      cumulative_rain_8h.area = a.terrasse;
      cumulative_rain_24h.area = a.terrasse;
      max_temp_90min.area = a.terrasse;
      gefuhlte_temperatur = { };
      bewolkung = { };
      forecast_peak_wind_12h = { };
    };
  };

  services.home-assistant.customComponents = [
    pkgs.home-assistant-custom-components.blitzortung
  ];

  services.dwd-proxy = {
    enable = true;
    inherit (private-settings.locations.homeCoordinates) latitude longitude;

    radiusKm = 600;
    masterSize = 2048;

    past = "65m";
    forecast = "35m";
    interval = "4m";

    port = 8080;
    openFirewall = true;
  };

  services.home-assistant.extraComponents = [
    "sun"
    "met"
    "statistics"
  ];

  services.home-assistant.config = {
    sun = { };

    # Blitzortung floods the DB otherwise.
    recorder.exclude.domains = [ "geo_location" ];

    sensor = [
      {
        platform = "statistics";
        name = "Cumulative Rain 24h";
        entity_id = e.sensor.wetterstation.precipitation;
        state_characteristic = "change";
        max_age.hours = 24;
        keep_last_sample = true;
      }
      {
        platform = "statistics";
        name = "Cumulative Rain 8h";
        entity_id = e.sensor.wetterstation.precipitation;
        state_characteristic = "change";
        max_age.hours = 8;
        keep_last_sample = true;
      }
      {
        platform = "statistics";
        name = "Max Temp 90min";
        entity_id = e.sensor.wetterstation.temperature;
        state_characteristic = "value_max";
        max_age.minutes = 90;
        keep_last_sample = true;
      }
      {
        platform = "derivative";
        name = "Rain Rate";
        source = e.sensor.wetterstation.precipitation;
        unit_time = "h";
        time_window = "00:05:00";
        round = 2;
      }
    ];

    template = [
      {
        sensor = [
          {
            name = "Gefühlte Temperatur";
            unique_id = "gefuhlte_temperatur";
            state = "{{ state_attr('${e.weather.zuhause_forecast}', 'apparent_temperature') | float(none) }}";
            unit_of_measurement = "°C";
            device_class = "temperature";
            state_class = "measurement";
          }
          {
            name = "Bewölkung";
            unique_id = "bewolkung";
            state = "{{ state_attr('${e.weather.zuhause_forecast}', 'cloud_coverage') | float(none) }}";
            unit_of_measurement = "%";
            state_class = "measurement";
          }
        ];
      }
      {
        trigger = [
          {
            trigger = "homeassistant";
            event = "start";
          }
          {
            trigger = "time_pattern";
            minutes = "/15";
          }
        ];
        action = [
          {
            action = "weather.get_forecasts";
            target.entity_id = e.weather.zuhause_forecast;
            data.type = "hourly";
            response_variable = "hourly";
          }
        ];
        sensor = [
          {
            name = "Forecast Peak Wind 12h";
            unique_id = "forecast_peak_wind_12h";
            state = ''
              {% set speeds = hourly['${e.weather.zuhause_forecast}'].forecast[:12]
                 | map(attribute='wind_speed', default=0) | map('float', 0) | list %}
              {{ speeds | max if speeds else 0 }}
            '';
            unit_of_measurement = "km/h";
            device_class = "wind_speed";
          }
        ];
      }
    ];
  };
}
