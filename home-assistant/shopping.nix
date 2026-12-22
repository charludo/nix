{
  hass.shopping = {
    todoEntity = "todo.shopping_list";
    stores = {
      REWE = {
        color = "red";
        icon = "mdi:cart";
        sections = [
          "Obst"
          "Gemüse"
          "Backwaren"
          "Aufstrich"
          "Cerealien"
          "Kaffee & Tee"
          "Salz & Gewürze"
          "Backzutaten"
          "Delikatessen"
          "Aufschnitt"
          "Nudeln"
          "Reis"
          "Tomatensoße"
          "Konserven"
          "Asia"
          "Soßen"
          "Essig"
          "Öl"
          "Fleisch"
          "Alkohol"
          "Eier"
          "Fisch"
          "Veganes"
          "Milchprodukte"
          "Frische Nudeln"
          "Schreibwaren"
          "Softdrinks"
          "Fruchtsäfte"
          "Reinigungsmittel"
          "Müll"
          "Zahnputz"
          "Kosmetik"
          "Seife & Shampoo"
          "Mexiko"
          "Süßwaren"
          "Snacks"
          "Tiefgefrorenes"
          "Sonstiges"
        ];
      };

      Carrefour = {
        color = "blue";
        icon = "mdi:cart";
        sections = [
          "Delikatessen"
          "Gemüse"
          "Obst"
          "Frische Nudeln"
          "Milchprodukte"
          "Eier"
          "Fleisch"
          "Aufschnitt"
          "Fisch"
          "Backwaren"
          "Alkohol"
          "Salz & Gewürze"
          "Kaffee & Tee"
          "Soßen"
          "Essig"
          "Öl"
          "Nudeln"
          "Tomatensoße"
          "Reis"
          "Mexiko"
          "Konserven"
          "Backzutaten"
          "Aufstrich"
          "Cerealien"
          "Reinigungsmittel"
          "Müll"
          "Softdrinks"
          "Fruchtsäfte"
          "Schreibwaren"
          "Seife & Shampoo"
          "Zahnputz"
          "Kosmetik"
          "Tiefgefrorenes"
          "Snacks"
          "Süßwaren"
          "Sonstiges"
        ];
      };

      Edeka = {
        color = "yellow";
        icon = "mdi:cart";
        sections = [
          "Gemüse"
          "Obst"
          "Veganes"
          "Frische Nudeln"
          "Eier"
          "Kosmetik"
          "Zahnputz"
          "Seife & Shampoo"
          "Reinigungsmittel"
          "Müll"
          "Essig"
          "Öl"
          "Konserven"
          "Soßen"
          "Aufstrich"
          "Cerealien"
          "Backwaren"
          "Kaffee & Tee"
          "Delikatessen"
          "Fisch"
          "Asia"
          "Backzutaten"
          "Nudeln"
          "Reis"
          "Tomatensoße"
          "Aufschnitt"
          "Milchprodukte"
          "Fleisch"
          "Salz & Gewürze"
          "Alkohol"
          "Softdrinks"
          "Fruchtsäfte"
          "Süßwaren"
          "Snacks"
          "Mexiko"
          "Schreibwaren"
          "Tiefgefrorenes"
          "Sonstiges"
        ];
      };

      Baumarkt = {
        color = "green";
        icon = "mdi:excavator";
        sections = [
          "Gartencenter"
          "Baumarkt"
          "Sonstiges"
        ];
      };

      Asiamarkt = {
        color = "blue";
        icon = "mdi:rice";
        sections = [
          "Asia"
          "Mexiko"
        ];
      };

      Apotheke = {
        color = "white";
        icon = "mdi:pill-multiple";
        sections = [
          "Apotheke"
        ];
      };
    };
  };

  services.home-assistant.config.input_text.einkauf_diktat = {
    name = "Einkaufsliste diktieren";
    max = 255;
  };
  services.home-assistant.config.counter.einkauf_diktat.name = "Einkaufsliste diktiert";

  hass.closestIntent.answerTimeouts = {
    einkauf_diktat_start = 30;
    einkauf_diktat = 30;
  };
}
