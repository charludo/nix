{
  lib,
  pkgs,
  config,
  ...
}:
let
  cfg = config.hass.closestIntent;
  yamlFormat = pkgs.formats.yaml { };
  voice = config.hass.voice;

  # One answer or short continuation: what may be said, and the full command it becomes.
  followUp = lib.types.submodule {
    options = {
      sentences = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        description = "Sentence patterns, with the same syntax and slot lists as intents";
      };
      command = lib.mkOption {
        type = lib.types.str;
        description = "The full sentence it runs; `{placeholders}` from its own slots, then the asking turn's";
      };
    };
  };

  langOf = i: if i.language != null then i.language else voice.defaultLanguage;

  intentSets = lib.concatMapAttrs (
    name: i:
    lib.mapAttrs (_: answers: {
      intent = name;
      language = langOf i;
      inherit answers;
    }) i.answers
  ) voice.intents;
  standaloneSets = lib.mapAttrs (_: answers: {
    language = voice.defaultLanguage;
    inherit answers;
  }) cfg.answerSets;
  answerSets = lib.mapAttrs (
    name: set:
    set // lib.optionalAttrs (cfg.answerTimeouts ? ${name}) { timeout = cfg.answerTimeouts.${name}; }
  ) (intentSets // standaloneSets);
  continuations = lib.filterAttrs (_: c: c != [ ]) (
    lib.mapAttrs (_: i: i.continuations) voice.intents
  );

  setNames =
    lib.concatMap (i: lib.attrNames i.answers) (lib.attrValues voice.intents)
    ++ lib.attrNames cfg.answerSets;
  # The answer set an intent's reprompt names, if it asks at all.
  repromptSet =
    i:
    if i.script == null || (i.script.reprompt or null) == null then
      null
    else
      i.script.reprompt.type or "plain";
in
{
  options.hass.closestIntent = {
    enable = lib.mkEnableOption "closest_intent fuzzy-match conversation agent";

    answerSets = lib.mkOption {
      type = lib.types.attrsOf (lib.types.listOf followUp);
      default = { };
      description = "Answer sets not owned by an intent, for questions automations ask (`closest_intent.expect`)";
    };

    answerTimeouts = lib.mkOption {
      type = lib.types.attrsOf lib.types.numbers.positive;
      default = { };
      description = "Seconds an expectation of the answer set waits for the answer, instead of `follow_up_timeout`";
    };

    followUps = lib.mkOption {
      inherit (yamlFormat) type;
      default = { };
      description = "Follow-up settings merged into closest_intent's config (`words`, `confirm_below`, `confirm`, `continuation`, `escape_score`, `follow_up_timeout`, `answers`)";
    };
  };

  options.hass.voice.intents = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule {
        options = {
          answers = lib.mkOption {
            type = lib.types.attrsOf (lib.types.listOf followUp);
            default = { };
            description = "Answer sets for this intent's questions; `script.reprompt.type` names the one a reply asks for";
          };
          continuations = lib.mkOption {
            type = lib.types.listOf followUp;
            default = [ ];
            description = "Short forms that continue this intent's reply after a lead word (\"und morgen?\")";
          };
        };
      }
    );
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = lib.allUnique setNames;
        message = "closest_intent answer set names must be unique across intents and hass.closestIntent.answerSets";
      }
      {
        assertion = lib.all (name: lib.elem name setNames) (lib.attrNames cfg.answerTimeouts);
        message = "hass.closestIntent.answerTimeouts names an answer set that does not exist";
      }
    ]
    ++ lib.mapAttrsToList (name: i: {
      assertion =
        repromptSet i == null
        || (
          if repromptSet i == "plain" then
            lib.length (lib.attrNames i.answers) == 1
          else
            i.answers ? ${repromptSet i}
        );
      message = "hass.voice.intents.${name}: script.reprompt.type `${toString (repromptSet i)}` names none of its answer sets (`plain` needs exactly one)";
    }) voice.intents;

    services.home-assistant.customComponents = [
      pkgs.ours.home-assistant.custom-components.closest_intent
    ];

    services.home-assistant.config.closest_intent = {
      threshold = 70;
      slot_threshold = 50;
      expansion_cap = 16;
      slot_extraction = true;
      include_builtins = false;
      builtin_allowlist = [ ];
    }
    // cfg.followUps
    // lib.optionalAttrs (answerSets != { }) { answer_sets = answerSets; }
    // lib.optionalAttrs (continuations != { }) { inherit continuations; };

    services.home-assistant.config.logger.logs."custom_components.closest_intent" = "debug";
  };
}
