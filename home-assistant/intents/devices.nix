{ config, lib, ... }:
let
  e = config.hass.entities;
  ack = lib.ha.voice.acknowledgeAction;

  devices = [
    {
      entity = e.switch.steckdose_wasserpumpe.switch;
      aliases = [
        "Wasserpumpe"
        "Pumpe"
      ];
    }
    {
      entity = e.fan.xiaomi_smart_fan;
      aliases = [
        "Ventilator"
        "Lüfter"
      ];
    }
    {
      entity = e.light.strahler.light;
      aliases = [ "Strahler" ];
    }
    {
      entity = e.switch.steckdose_pflanzenlicht.switch;
      aliases = [
        "Pflanzlicht"
        "Pflanzenlicht"
      ];
    }
  ];

  geraetSlotValues = lib.concatMap (
    d:
    map (alias: {
      "in" = alias;
      out = d.entity;
    }) d.aliases
  ) devices;

  spokenName = "state_attr(geraet, 'friendly_name') or Gerät";

  # The room lights: the lights declared in this config. HA's light domain
  # also holds the printer's chamber light and the satellite's LED ring, and
  # the Pflanzlicht is a switch (wall socket).
  roomLights = map (l: l.light) (lib.attrValues e.light);

  lichtSlotValues = lib.filter (v: lib.hasPrefix "light." v.out) geraetSlotValues;
in
{
  hass.voice.intents = {
    DeviceTurnOn = ack {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Schalte [den | die | das ]{geraet} an[schalten|machen]"
        "Schalte [den | die | das ]{geraet} ein[schalten|machen]"
        "Mach [den | die | das ]{geraet} an[schalten|machen]"
        "Mach [den | die | das ]{geraet} ein[schalten|machen]"
        "[den | die | das ]{geraet} an[schalten|machen]"
        "[den | die | das ]{geraet} ein[schalten|machen]"
      ];
      lists.geraet.values = geraetSlotValues;
      continuations = [
        {
          sentences = [ "[den |die |das ]{geraet}" ];
          command = "Schalte {geraet} an";
        }
        {
          sentences = [ "[das ]Licht" ];
          command = "Licht an";
        }
      ];
      script = {
        action = [
          {
            action = "homeassistant.turn_on";
            target.entity_id = "{{ geraet }}";
          }
        ];
        speech.text = "{{ ${spokenName} }} eingeschaltet.";
      };
    };

    DeviceTurnOff = ack {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Schalte [den | die | das ]{geraet} aus[schalten]"
        "Mach [den | die | das ]{geraet} aus[schalten]"
        "[den | die | das ]{geraet} aus[schalten]"
      ];
      lists.geraet.values = geraetSlotValues;
      continuations = [
        {
          sentences = [ "[den |die |das ]{geraet}" ];
          command = "Schalte {geraet} aus";
        }
        {
          sentences = [ "[das ]Licht" ];
          command = "Licht aus";
        }
      ];
      script = {
        action = [
          {
            action = "homeassistant.turn_off";
            target.entity_id = "{{ geraet }}";
          }
        ];
        speech.text = "{{ ${spokenName} }} ausgeschaltet.";
      };
    };

    LichtAus = ack {
      sentences = [
        "[das|alle] Licht[er] aus[schalten|machen]"
        "[Mach|Schalte] [das|alle] Licht[er] aus"
      ];
      script = {
        action = [
          {
            action = "light.turn_off";
            target.entity_id = roomLights;
          }
        ];
        speech.text = "Licht aus.";
      };
    };

    # "Licht an" went to the Pflanzlicht (DeviceTurnOn, Nov 13).
    LichtAn = ack {
      sentences = [
        "[das|alle] Licht[er] an[schalten|machen]"
        "[Mach|Schalte] [das|alle] Licht[er] an"
      ];
      script = {
        action = [
          {
            action = "light.turn_on";
            target.entity_id = roomLights;
          }
        ];
        speech.text = "Licht an.";
      };
    };

    # "Strahler auf 50 %" switched it off (DeviceTurnOff, Nov 15).
    LichtHelligkeit = ack {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "[den |die |das ]{licht} auf {helligkeit} [Prozent]"
        "(Stelle|Dimme) [den |die |das ]{licht} auf {helligkeit} [Prozent]"
        "(Schalte|Mach) [den |die |das ]{licht} auf {helligkeit} [Prozent]"
      ];
      lists = {
        licht.values = lichtSlotValues;
        helligkeit.values = lib.ha.voice.numberSlotValues 1 100;
      };
      script = {
        action = [
          {
            action = "light.turn_on";
            target.entity_id = "{{ licht }}";
            data.brightness_pct = "{{ helligkeit | int }}";
          }
        ];
        speech.text = "{{ state_attr(licht, 'friendly_name') or 'Licht' }} auf {{ helligkeit }}%.";
      };
    };

    DeviceStatus = {
      sentences = [
        "Ist [der |die |das ]{geraet} (an|aus)[geschaltet]"
      ];
      lists.geraet.values = geraetSlotValues;
      script.speech.text = "{{ ${spokenName} }} ist aktuell {{ 'an' if is_state(geraet, 'on') else 'aus' }}.";
    };
  };
}
