{ config, ... }:
let
  co2 = config.hass.entities.sensor.aranet4;
in
{
  hass.voice.intents.Luftqualitaet = {
    sentences = [ "Wie ist die Luft[qualität] [im Büro]" ];
    script.speech.text = ''
      {% if states('${co2.carbon_dioxide}') | is_number %}
      C O 2 liegt bei {{ states('${co2.carbon_dioxide}') | int }} pe pe em.
      {%- set t = states('${co2.threshold}') %}
      {%- if t == 'green' %} Du kannst das Fenster schließen.
      {%- elif t == 'red' %} Du solltest lüften.
      {%- endif %}
      {% else %}
      Der CO2-Sensor ist gerade nicht erreichbar.
      {% endif %}
    '';
  };
}
