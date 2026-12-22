{ config, lib, ... }:
let
  ack = lib.ha.voice.acknowledgeAction;
  inherit (lib.ha.voice) respondWith;
  diktat = "input_text.einkauf_diktat";
  diktatCount = "counter.einkauf_diktat";

  addItem = entity: {
    action = "todo.add_item";
    data.item = "{{ item }}";
    target.entity_id = entity;
  };
  resetDiktat = [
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
        action = [ (addItem config.hass.shopping.todoEntity) ];
      };
    };

    EinkaufDiktat = lib.ha.voice.acknowledgeAlways {
      sentences = [
        "(Setze|Setz|Schreib|Pack|Tu) folgende (Dinge|Sachen|Artikel|Produkte) auf (die|meine) Einkaufsliste"
        "Ich diktiere dir jetzt die Einkaufsliste"
      ];
      answers.einkauf_diktat_start = diktatAnswers;
      script = {
        action = resetDiktat;
        speech.text = "Ich höre zu.";
        reprompt = {
          type = "einkauf_diktat_start";
          text = "Was noch?";
        };
      };
    };

    EinkaufDiktatAdd = lib.ha.voice.acknowledgeAlways {
      sentences = [ "Diktatartikel Einkauf {item}" ];
      lists.item.wildcard = true;
      answers.einkauf_diktat = diktatAnswers;
      script = {
        action = [
          (addItem config.hass.shopping.todoEntity)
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
        ]
        ++ resetDiktat
        ++ respondWith "summary";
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

    EinkaufslisteDrucken = ack {
      sentences = [
        "(druck|drucke) [mir] [die|meine] Einkaufsliste [(für|vom|von|bei) [den|die|das|dem] {markt}] [aus]"
        "[die|meine] Einkaufsliste [(für|vom|von|bei) [den|die|das|dem] {markt}] drucken"
      ];
      lists.markt.values = lib.attrNames config.hass.shopping.stores;
      answers.einkauf_druck_markt = [
        {
          sentences = [ "[(für|vom|von|bei) [den|die|das|dem]] {markt}" ];
          command = "Drucke die Einkaufsliste für {markt}";
        }
      ];
      script = {
        action = [
          (lib.ha.voice.stopIf "{{ markt | default('') == '' }}" "no store")
          {
            action = "script.turn_on";
            target.entity_id = "script.einkaufsliste_drucken";
            data.variables.store = "{{ markt }}";
          }
        ]
        ++ lib.ha.voice.respond { status = "ok"; };
        speech.text = ''
          {%- if action_response.reason == 'no store' -%}Für welchen Markt?
          {%- else -%}Die Einkaufsliste für {{ markt }} wird gedruckt.
          {%- endif -%}
        '';
        reprompt = {
          type = "einkauf_druck_markt";
          text = "{{ 'Für welchen Markt?' if action_response.reason == 'no store' else '' }}";
        };
      };
    };

    ToDoAdd = {
      sentences = [
        # One pattern per verb: merged, "tu …" and "schreib …" get cut off.
        "setze {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "setz {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "pack {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "tu {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "schreib {item} auf (die|meine) (ToDo|To-Do|To Do)-Liste"
        "Füge {item} zur ToDo-Liste hinzu"
      ];
      lists.item.wildcard = true;
      continuations = [
        {
          sentences = [ "[außerdem|zusätzlich] noch {item}" ];
          command = "Setze {item} auf die ToDo-Liste";
        }
      ];
      script = {
        speech.text = ''"{{ item }}" auf ToDo-Liste gesetzt.'';
        action = [ (addItem "todo.todo_liste") ];
      };
    };
  };
}
