{
  lib,
  stores,
  todoEntity,
}:
let
  inherit (lib) ha;
  sensor = "sensor.grocery_categorize_einkaufsliste";

  mkStoreButton =
    name: spec:
    ha.mkServiceButton {
      inherit name;
      inherit (spec) icon;
      service = "grocery_categorize.render";
      serviceData.store = name;
      haptic = "medium";
      bg = "var(--${spec.color})";
      fg = "var(--black)";
    };

  printButton = ha.mkServiceButton {
    name = "Print";
    icon = "mdi:printer";
    haptic = "medium";
    service = "script.einkaufsliste_drucken";
  };

  liste = ''
    {%- set s = states.${sensor} -%}
    {%- set l = s.attributes if s else {} -%}
    {%- if l.sections is defined -%}
    *{{ l.generated_at[:10] }}*
    *{{ l.store }}*
    <br>
    {% for s in l.sections %}
    ### {{ s.name }}
    {% for i in s['items'] %}{{ i.label }}{% if i.details %} *({{ i.details | join(', ') }})*{% endif %}
    {% endfor %}<br>
    {% endfor %}
    {%- if not l.sections %}_Keine Einträge._{% endif %}
    {%- if l.elsewhere %}
    *(Nicht bei {{ l.store }}: {{ l.elsewhere | join(', ') }})*
    {%- endif -%}
    {%- else -%}
    _Tippe einen Markt an, um die Liste zu generieren._
    {%- endif -%}
  '';

  buttons = lib.mapAttrsToList mkStoreButton stores ++ [ printButton ];
in
{
  type = "sections";
  max_columns = 1;
  path = "einkaufsliste";
  icon = "mdi:cart";
  header.card = ha.mkBadgeTitleCard {
    name = "Einkaufsliste";
    badgeCard = ha.mkHeaderBadge {
      entity = todoEntity;
      name = ''[[[ return states["${todoEntity}"].state + " Einträge"; ]]]'';
      tapAction = {
        action = "navigate";
        navigation_path = "/todo?entity_id=${todoEntity}";
        haptic = "medium";
      };
    };
  };
  sections = [
    {
      type = "grid";
      cards = ha.mkButtonGrid 3 buttons ++ [
        {
          type = "markdown";
          content = liste;
        }
      ];
    }
  ];
}
