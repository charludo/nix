{ config, lib, ... }:
let
  e = config.hass.entities;
  inherit (lib.ha) voice;
  q = config.hass.receiptPrinter.jinja;
  sensor = "sensor.grocery_categorize_einkaufsliste";
  waste = lib.attrValues config.hass.wasteCollection.collections;
  conditions = import ./weather-conditions.nix;

  print = xml: {
    action = "script.quittung_drucken";
    data.xml = xml;
    response_variable = "druck";
  };

  einkaufsliste = ''
    ${q}
    {%- set l = liste -%}
    {{ q_small(l.generated_at[:10]) }}{{ q_small(l.store) }}{{ q_nl() }}
    {%- for s in l.sections -%}
      {{ q_subheading(s.name) }}
      {%- for i in s['items'] %}{{ q_item(i.label, i.details) }}{% endfor -%}
      {{ q_nl() }}
    {%- endfor -%}
    {%- if not l.sections %}{{ q_text('Keine Einträge.') }}{{ q_nl() }}{% endif -%}
    {%- if l.elsewhere %}{{ q_small('Nicht bei ' ~ l.store ~ ': ' ~ l.elsewhere | join(', ')) }}{% endif -%}
    {{ q_cut() }}
  '';

  morgenzettel = ''
    ${q}
    ${voice.jinja}
    {%- set heute = now().date() -%}
    {{ q_small(wochentag(now()) ~ ', ' ~ now().strftime('%d.%m.%Y')) }}{{ q_nl() }}

    {%- set d = (wetter.get('${e.weather.zuhause_forecast}', {}).get('forecast', []) | first) or {} -%}
    {{ q_heading('Wetter') }}
    {%- if d -%}
      {{ q_text(${builtins.toJSON conditions}.get(d.condition, d.condition) ~ ', ' ~ komma(d.templow | float(0)) ~ ' bis ' ~ komma(d.temperature | float(0)) ~ ' °C') }}
      {%- if d.precipitation | default(0) | float(0) > 0 -%}
        {{ q_text('Regen: ' ~ komma(d.precipitation | float(0)) ~ ' mm (' ~ (d.precipitation_probability | default(0) | int) ~ ' %)') }}
      {%- endif -%}
    {%- else %}{{ q_text('Keine Vorhersage.') }}{% endif -%}
    {%- set wind = states('${e.sensor.forecast_peak_wind_12h}') | float(0) -%}
    {%- if wind >= 40 %}{{ q_text('Wind bis ' ~ (wind | round(0) | int) ~ ' km/h') }}{% endif -%}
    {{ q_nl() }}

    {%- set ns = namespace(muell=[]) -%}
    {%- for c in ${builtins.toJSON (map (c: { inherit (c) name sensor; }) waste)} -%}
      {%- set t = strptime(states(c.sensor), '%Y-%m-%d', none) -%}
      {%- if t is not none -%}
        {%- set n = (t.date() - heute).days -%}
        {%- if n == 0 %}{% set ns.muell = ns.muell + [c.name ~ ': heute Abholung'] %}{% endif -%}
        {%- if n == 1 %}{% set ns.muell = ns.muell + [c.name ~ ': heute rausstellen'] %}{% endif -%}
      {%- endif -%}
    {%- endfor -%}
    {%- if ns.muell -%}
      {{ q_heading('Müll') }}
      {%- for m in ns.muell %}{{ q_text(m) }}{% endfor -%}
      {{ q_nl() }}
    {%- endif -%}

    {%- set ns.termine = [] -%}
    {%- for cal, r in termine.items() -%}
      {%- for ev in r.events -%}
        {%- set ns.termine = ns.termine + [dict(ev, kalender=(state_attr(cal, 'friendly_name') or cal).removeprefix('Remembrance '))] -%}
      {%- endfor -%}
    {%- endfor -%}
    {{ q_heading('Termine') }}
    {%- for t in ns.termine | sort(attribute='start') -%}
      {%- set zeit = 'ganztägig' if t.start | length == 10 else (as_local(as_datetime(t.start))).strftime('%H:%M') -%}
      {{ q_item(zeit ~ '  ' ~ t.summary, [t.kalender]) }}
    {%- else %}{{ q_text('Keine Termine.') }}{% endfor -%}
    {{ q_cut() }}
  '';

  tuerlog = text: ''
    ${q}
    {{ q_text(now().strftime('%H:%M:%S') ~ '  ${text}') }}
  '';
in
{
  hass.receiptPrinter.host = "192.168.24.204";

  hass.scripts.einkaufsliste_drucken = {
    alias = "Einkaufsliste drucken";
    icon = "mdi:printer-pos";
    mode = "queued";
    fields.store = {
      name = "Markt";
      description = "Ohne Markt wird die gerade angezeigte Liste neu sortiert und gedruckt";
      selector.text = { };
    };
    sequence = [
      { variables.markt = "{{ store | default('', true) or state_attr('${sensor}', 'store') or '' }}"; }
      (voice.stopIf "{{ markt == '' }}" "no store")
      {
        action = "grocery_categorize.render";
        data.store = "{{ markt }}";
        response_variable = "liste";
      }
      (print einkaufsliste)
    ]
    ++ voice.respondWith "druck";
  };

  hass.scripts.morgenzettel_drucken = {
    alias = "Morgenzettel drucken";
    icon = "mdi:printer-pos";
    mode = "single";
    sequence = [
      {
        action = "weather.get_forecasts";
        target.entity_id = e.weather.zuhause_forecast;
        data.type = "daily";
        response_variable = "wetter";
        continue_on_error = true;
      }
      {
        action = "calendar.get_events";
        target.entity_id = "{{ states.calendar | map(attribute='entity_id') | reject('in', ${
          builtins.toJSON (map (c: c.calendar) waste)
        }) | list }}";
        data = {
          start_date_time = "{{ today_at() }}";
          end_date_time = "{{ today_at() + timedelta(days=1) }}";
        };
        response_variable = "termine";
      }
      { variables.wetter = "{{ wetter | default({}) }}"; }
      (print morgenzettel)
    ]
    ++ voice.respondWith "druck";
  };

  hass.automations = {
    morgenzettel = {
      alias = "Morgenzettel drucken";
      trigger = [
        {
          trigger = "time";
          at = "07:00:00";
        }
      ];
      action = [ { action = "script.morgenzettel_drucken"; } ];
    };

    tuerprotokoll = {
      alias = "Türprotokoll drucken";
      mode = "queued";
      trigger = [
        {
          trigger = "state";
          entity_id = e.input_boolean.turalarm;
          from = "off";
          to = "on";
          id = "scharf";
        }
        {
          trigger = "state";
          entity_id = e.input_boolean.turalarm;
          from = "on";
          to = "off";
          id = "aus";
        }
        {
          trigger = "state";
          entity_id = e.binary_sensor.tursensor.opening;
          from = "off";
          to = "on";
          id = "auf";
        }
        {
          trigger = "state";
          entity_id = e.binary_sensor.tursensor.opening;
          from = "on";
          to = "off";
          id = "zu";
        }
      ];
      condition = [
        {
          condition = "or";
          conditions = [
            {
              condition = "trigger";
              id = [
                "scharf"
                "aus"
              ];
            }
            {
              condition = "state";
              entity_id = e.input_boolean.turalarm;
              state = "on";
            }
          ];
        }
      ];
      action = [
        {
          choose = [
            {
              conditions = [
                {
                  condition = "trigger";
                  id = "scharf";
                }
              ];
              sequence = [
                (print ''
                  ${q}
                  {{ q_small('Türalarm scharf · ' ~ now().strftime('%d.%m.%Y %H:%M')) }}{{ q_nl() }}
                '')
              ];
            }
            {
              conditions = [
                {
                  condition = "trigger";
                  id = "aus";
                }
              ];
              sequence = [
                (print ''
                  ${q}
                  {{ q_nl() }}{{ q_small('Türalarm aus · ' ~ now().strftime('%d.%m.%Y %H:%M')) }}{{ q_cut() }}
                '')
              ];
            }
            {
              conditions = [
                {
                  condition = "trigger";
                  id = "auf";
                }
              ];
              sequence = [ (print (tuerlog "Tür geöffnet")) ];
            }
          ];
          default = [ (print (tuerlog "Tür geschlossen")) ];
        }
      ];
    };
  };
}
