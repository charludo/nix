{ config, lib, ... }:
let
  ack = lib.ha.voice.acknowledgeAction;
  diktat = "input_text.einkauf_diktat";
  diktatCount = "counter.einkauf_diktat";

  diktatAnswers = [
    {
      sentences = [
        "[ich bin] fertig [damit]"
        "ende"
        "das (wars|war es|wär's|wäre es|wäre alles) [dann]"
        "das war's [dann]"
        "[das ist] alles [so]"
        "sonst nichts"
        "nichts mehr"
        "mehr nicht"
      ];
      command = "Diktatabschluss Einkauf";
    }
    {
      sentences = [ "{item}" ];
      command = "Diktatartikel Einkauf {item}";
    }
  ];
in
{
  services.home-assistant.config.input_text.einkauf_diktat = {
    name = "Einkaufsliste diktieren";
    max = 255;
  };
  services.home-assistant.config.counter.einkauf_diktat.name = "Einkaufsliste diktiert";

  hass.closestIntent.answerTimeouts = {
    einkauf_diktat_start = 30;
    einkauf_diktat = 30;
  };

  hass.voice.intents = {
    EinkaufAdd = {
      sentences = [
        "(setze|setz|pack|tu|schreib) {item} auf (die|meine) Einkaufsliste"
        "Füge {item} zur Einkaufsliste hinzu"
      ];
      lists.item.wildcard = true;
      continuations = [
        {
          sentences = [ "[außerdem|zusätzlich] noch {item}" ];
          command = "Setze {item} auf die Einkaufsliste";
        }
      ];
      script = {
        speech.text = ''"{{ item }}" hinzugefügt.'';
        action = [
          {
            action = "todo.add_item";
            data.item = "{{ item }}";
            target.entity_id = config.hass.shopping.todoEntity;
          }
        ];
      };
    };

    EinkaufDiktat = ack {
      sentences = [
        "(Setze|Setz|Schreib|Pack|Tu) folgende (Dinge|Sachen|Artikel|Produkte) auf (die|meine) Einkaufsliste"
        "Ich diktiere dir jetzt die Einkaufsliste"
      ];
      answers.einkauf_diktat_start = diktatAnswers;
      script = {
        action = [
          {
            action = "input_text.set_value";
            target.entity_id = diktat;
            data.value = "";
          }
          {
            action = "counter.reset";
            target.entity_id = diktatCount;
          }
        ];
        speech.text = "Ich höre zu.";
        reprompt = {
          type = "einkauf_diktat_start";
          text = "Was noch?";
        };
      };
    };

    EinkaufDiktatAdd = ack {
      sentences = [ "Diktatartikel Einkauf {item}" ];
      lists.item.wildcard = true;
      answers.einkauf_diktat = diktatAnswers;
      script = {
        action = [
          {
            action = "todo.add_item";
            data.item = "{{ item }}";
            target.entity_id = config.hass.shopping.todoEntity;
          }
          {
            action = "counter.increment";
            target.entity_id = diktatCount;
          }
          {
            action = "input_text.set_value";
            target.entity_id = diktat;
            data.value = "{{ (states('${diktat}') ~ '|' ~ item) | trim('|') }}";
            continue_on_error = true;
          }
        ];
        speech.text = ''"{{ item }}" hinzugefügt.'';
        reprompt = {
          type = "einkauf_diktat";
          text = "Was noch?";
        };
      };
    };

    EinkaufDiktatEnde = {
      sentences = [ "Diktatabschluss Einkauf" ];
      script = {
        action = [
          {
            variables.summary = {
              text = "{{ states('${diktat}') }}";
              count = "{{ states('${diktatCount}') }}";
            };
          }
          {
            action = "input_text.set_value";
            target.entity_id = diktat;
            data.value = "";
          }
          {
            action = "counter.reset";
            target.entity_id = diktatCount;
          }
          {
            stop = "";
            response_variable = "summary";
          }
        ];
        speech.text = ''
          {% set items = action_response.text.split('|') | select | list %}
          {% set n = action_response.count | int(0) %}
          {% if n == 0 %}Alles klar, ich habe nichts erfasst.
          {% elif n == 1 %}Alles klar, ich habe einen Artikel erfasst{{ ': ' ~ items[0] if items }}.
          {% else %}Alles klar, ich habe folgende {{ n }} Artikel erfasst: {{ items | join(', ') }}{{ ' und weitere' if items | length < n }}.
          {% endif %}
        '';
      };
    };

    ToDoAdd = {
      sentences = [
        # One per verb: closest_intent expands a pattern into at most 16
        # forms, and as one pattern "tu …" and "schreib …" were cut off.
        "setze {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "setz {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "pack {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "tu {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "schreib {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "Füge {item} zur ToDo-Liste hinzu"
      ];
      continuations = [
        {
          sentences = [ "[außerdem|zusätzlich] noch {item}" ];
          command = "Setze {item} auf die ToDo-Liste";
        }
      ];
      script = {
        speech.text = ''"{{ item }}" auf ToDo-Liste gesetzt.'';
        action = [
          {
            action = "todo.add_item";
            data.item = "{{ item }}";
            target.entity_id = "todo.todo_liste";
          }
        ];
      };
    };
  };
}
