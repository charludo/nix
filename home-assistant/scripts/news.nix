{ config, ... }:
{
  hass.scripts.daily_summary = {
    alias = "Tägliche Zusammenfassung";
    icon = "mdi:newspaper-variant";
    mode = "restart";
    sequence = config.hass.news.actions.summary;
  };
}
