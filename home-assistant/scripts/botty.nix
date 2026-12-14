{ config, ... }:
let
  inherit (config.hass.botty) vacuumCmd;

  mkResetScript =
    { alias, consumable }:
    {
      inherit alias;
      sequence = [
        (vacuumCmd {
          command = "reset_consumable";
          params = [ consumable ];
        })
      ];
    };
in
{
  hass.scripts = {
    botty_zurueckkehren = {
      alias = "Botty Zurückkehren";
      icon = "mdi:robot-vacuum";
      sequence = [
        (vacuumCmd { command = "app_pause"; })
        { delay.seconds = 2; }
        (vacuumCmd { command = "app_charge"; })
      ];
    };

    botty_pausieren = {
      alias = "Botty Pausieren";
      icon = "mdi:robot-vacuum";
      sequence = [ (vacuumCmd { command = "app_pause"; }) ];
    };

    botty_fortsetzen = {
      alias = "Botty Fortsetzen";
      icon = "mdi:robot-vacuum";
      sequence = [ (vacuumCmd { command = "resume_zoned_clean"; }) ];
    };

    botty_main_brush_reset = mkResetScript {
      alias = "Botty main brush reset";
      consumable = "main_brush_work_time";
    };

    botty_side_brush_reset = mkResetScript {
      alias = "Botty side brush reset";
      consumable = "side_brush_work_time";
    };

    botty_filter_reset = mkResetScript {
      alias = "Botty filter reset";
      consumable = "filter_work_time";
    };

    botty_sensor_cleaning_reset = mkResetScript {
      alias = "Botty sensor cleaning reset";
      consumable = "sensor_dirty_time";
    };
  };
}
