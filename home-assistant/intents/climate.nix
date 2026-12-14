{ lib, config, ... }:
let
  areasWithClimate = lib.filterAttrs (
    _: a: a.temperatureEntity != null && a.humidityEntity != null
  ) config.hass.areas;

in
{
  hass.voice.intents.Temperatur = {
    sentences = [
      "Wie (warm ist es|ist die Temperatur|feucht ist es|warm haben wir es|feucht haben wir es) im {raum}"
      "Welche [Temperatur|Luftfeuchtigkeit] (haben wir|ist) im {raum}"
    ];
    lists.raum.values = lib.attrNames areasWithClimate;
    continuations = [
      {
        sentences = [ "[im|in der|auf der] {raum}" ];
        command = "Wie warm ist es im {raum}";
      }
    ];
    script.speech.text = ''
      ${lib.ha.voice.jinja}
      {% set s = ${
        builtins.toJSON (
          lib.mapAttrs (_: a: [
            a.temperatureEntity
            a.humidityEntity
          ]) areasWithClimate
        )
      }[raum] %}
      Im {{ raum }} sind es {{ komma(states(s[0]) | float) }} Grad bei {{ states(s[1]) | float | round(0) | int }}% Luftfeuchtigkeit.
    '';
  };
}
