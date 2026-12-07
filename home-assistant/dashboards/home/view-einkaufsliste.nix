{
  lib,
  stores,
  todoEntity,
}:
let
  inherit (lib) ha;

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
    tapAction = {
      action = "navigate";
      navigation_path = "/grocery-categorize?print";
      haptic = "medium";
    };
  };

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
          content = "{{ state_attr('sensor.grocery_categorize_einkaufsliste', 'markdown') or '_Tippe einen Markt an, um die Liste zu generieren._' }}";
        }
      ];
    }
  ];
}
