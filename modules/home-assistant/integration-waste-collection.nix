{
  lib,
  config,
  pkgs,
  ...
}:
let
  cfg = config.hass.wasteCollection;

  date = lib.types.strMatching "[0-9]{4}-[0-9]{2}-[0-9]{2}";

  collections = lib.attrValues cfg.collections;
in
{
  options.hass.wasteCollection = {
    collections = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { name, config, ... }:
          {
            options = {
              slug = lib.mkOption {
                type = lib.types.str;
                default = name;
                readOnly = true;
                description = "Attribute name; the sensor becomes sensor.muell_<slug>.";
              };

              name = lib.mkOption {
                type = lib.types.str;
                description = "Collection type as spoken in answers, e.g. \"Restmüll\".";
              };

              subject = lib.mkOption {
                type = lib.types.str;
                default = config.name;
                defaultText = lib.literalExpression "name";
                example = "der Restmüll";
                description = "Grammatical subject in answers, with article if needed.";
              };

              plural = lib.mkOption {
                type = lib.types.bool;
                default = false;
                description = "Whether `subject` takes plural verbs (\"müssen\", \"werden\").";
              };

              aliases = lib.mkOption {
                type = lib.types.listOf lib.types.str;
                default = [ ];
                description = "Spoken names the voice intents match on.";
              };

              weekday = lib.mkOption {
                type = lib.types.enum [
                  "MO"
                  "TU"
                  "WE"
                  "TH"
                  "FR"
                  "SA"
                  "SU"
                ];
                description = "Weekday of the regular collection.";
              };

              everyWeeks = lib.mkOption {
                type = lib.types.ints.positive;
                default = 1;
                description = "Collect every this many weeks.";
              };

              start = lib.mkOption {
                type = date;
                description = "A known regular collection date; anchors the interval.";
              };

              until = lib.mkOption {
                type = date;
                description = ''
                  Last day the calendar is valid. Required: without it the static
                  source silently stops after 10 occurrences.
                '';
              };

              moved = lib.mkOption {
                type = lib.types.attrsOf date;
                default = { };
                example = {
                  "2026-12-24" = "2026-12-26";
                };
                description = "Regular date → actual date.";
              };

              cancelled = lib.mkOption {
                type = lib.types.listOf date;
                default = [ ];
                description = "Regular dates on which nothing is collected.";
              };

              extraDates = lib.mkOption {
                type = lib.types.listOf date;
                default = [ ];
                description = "Additional collection dates outside the regular interval.";
              };

              sensor = lib.mkOption {
                type = lib.types.str;
                readOnly = true;
                default = "sensor.muell_${name}";
                description = "Entity whose state is the next collection date (ISO).";
              };

              calendar = lib.mkOption {
                type = lib.types.str;
                readOnly = true;
                default = "calendar.muell_${name}";
                description = "Calendar entity listing every collection date (any day can be asked for).";
              };
            };
          }
        )
      );
      default = { };
    };
  };

  config = lib.mkIf (cfg.collections != { }) {
    services.home-assistant.customComponents = [
      pkgs.home-assistant-custom-components.waste_collection_schedule
    ];

    services.home-assistant.config.waste_collection_schedule = {
      # From this time on the sensors skip today's collection and show the next one;
      # the bags are long gone by then, so voice answers move on to the next date.
      day_switch_time = "11:00";

      sources = map (c: {
        name = "static";
        calendar_title = "muell_${c.slug}";
        args = {
          type = c.name;
          frequency = "WEEKLY";
          interval = c.everyWeeks;
          weekdays = c.weekday;
          inherit (c) start until;
          excludes = lib.attrNames c.moved ++ c.cancelled;
          dates = lib.attrValues c.moved ++ c.extraDates;
        };
      }) collections;

      sensors = lib.imap0 (i: c: {
        name = "muell_${c.slug}";
        source_index = i;
        value_template = "{{ value.date.isoformat() }}";
      }) collections;
    };

    # The calendar title gives the entity id; the name people see is the collection's.
    services.home-assistant.config.homeassistant.customize = lib.listToAttrs (
      map (c: lib.nameValuePair c.calendar { friendly_name = c.name; }) collections
    );

    hass.devices.sensors = lib.mapAttrs' (
      slug: _: lib.nameValuePair "muell_${slug}" { }
    ) cfg.collections;
  };
}
