{
  lib,
  linkFarm,
  writeText,
}:
let
  # Our own microWakeWord models, trained with wakesmith v0.4.8 (plus local
  # patches) on the living room: German Piper and Pocket TTS voices, real tries
  # and false wakes from the satellite, the room's own background as
  # augmentation noise (see voice-pipeline/wakeword/RECIPE.md and "Wake word —
  # v7 plan.md"). Own ids, so they don't shadow LVA's built-in `alexa`.
  #
  # probabilityCutoff is only the default: once a sensitivity is set on the
  # device page in Home Assistant, LVA uses that instead (per wake word slot).
  #
  # Numbers of the v7 and older models: 6 labelled test days (140 h; tries:
  # Alexa 111, Computer 145) the models never trained on. Cutoff = the highest
  # that still catches as many tries as at 0.1 false wakes/h. The runs were
  # picked on these days too, so expect slightly less on new ones. Each model file is named after its run;
  # to switch, swap the commented `file`/`probabilityCutoff` pair.
  models = {
    computer_wohnzimmer = {
      name = "Computer (Wohnzimmer)";
      phrase = "Computer";
      # v8.5 final, M model, 40k steps, negatives x32, trained on all data up to
      # 2026-12-18 (seed 1 of 32; the lowest healthy seed, see the picks in
      # voice-training-pipeline data/results/final-2026-12-18). The cutoff is
      # calibrated in-sample, so it is a default for the Thursday rescoring.
      file = ./computer-v85f-c1.tflite;
      probabilityCutoff = 0.995;
      # v7, M model, 40k steps, negatives x32: 141/145 tries, Charlotte 133/135
      # (with TV or music on 39/41), Marie 8/10, 12 false wakes (0.09/h).
      # At 0.95 instead: 139/145, Charlotte 131/135 (TV 38/41), Marie 8/10,
      # 8 false wakes (0.06/h).
      # file = ./computer-v7hx32m40-c1.tflite;
      # probabilityCutoff = 0.93;
      # v7, S model, negatives x16, fewer false wakes: 137/145, Charlotte
      # 130/135 (TV 36/41), Marie 7/10, 5 false wakes (0.04/h).
      # file = ./computer-v7h-c3.tflite;
      # probabilityCutoff = 0.975;
      # v5 (live until Nov 25): 135/145, Charlotte 127/135 (TV 33/41),
      # Marie 8/10, 7 false wakes (0.05/h).
      # file = ./computer-v5nw8-c6.tflite;
      # probabilityCutoff = 0.95;
    };
    alexa_wohnzimmer = {
      name = "Alexa (Wohnzimmer)";
      phrase = "Alexa";
      # v8.5 final, M model, 40k steps, negatives x32, trained on all data up to
      # 2026-12-18 (seed 6 of 32). The cutoff is calibrated in-sample, so it is
      # a default for the Thursday rescoring. Seed 6 over seed 1: seed 1 (and 23
      # more seeds) woke on the timer chime from the Sonos over music.
      file = ./alexa-v85f-c6.tflite;
      probabilityCutoff = 0.94;
      # v8.5 final, seed 1 (live Dec 19–22).
      # file = ./alexa-v85f-c1.tflite;
      # probabilityCutoff = 0.97;
      # v7, M model, 40k steps, negatives x48: 98/111 tries, Marie 55/62 (with
      # TV or music on 14/15), Charlotte 43/49 (TV 22/27), 13 false wakes
      # (0.09/h).
      # file = ./alexa-v7hx48m40-c15.tflite;
      # probabilityCutoff = 0.845;
      # v7, M model, 40k steps, negatives x32, more of Charlotte's tries over
      # TV and fewer false wakes: 98/111, Marie 54/62 (TV 13/15), Charlotte
      # 44/49 (TV 23/27), 10 false wakes (0.07/h).
      # file = ./alexa-v7hx32m40-c44.tflite;
      # probabilityCutoff = 0.94;
      # v5 (live until Nov 25): 89/111, Marie 47/62 (TV 13/15), Charlotte
      # 42/49 (TV 22/27), 11 false wakes (0.08/h).
      # file = ./alexa-v5nw8-c4.tflite;
      # probabilityCutoff = 0.95;
    };
  };

  # microWakeWord's model manifest, as wakesmith exports it (the M models need
  # no larger tensor arena: scored with the same pymicro-wakeword as LVA).
  manifest =
    id: m:
    writeText "${id}.json" (
      builtins.toJSON {
        type = "micro";
        wake_word = m.name;
        author = "wakesmith";
        website = "https://github.com/HuskerMinion/wakesmith";
        model = "${id}.tflite";
        trained_languages = [ "de" ];
        version = 2;
        micro = {
          probability_cutoff = m.probabilityCutoff;
          sliding_window_size = 5;
          feature_step_size = 10;
          tensor_arena_size = 30000;
          minimum_esphome_version = "2024.7.0";
        };
      }
    );
in
(linkFarm "wohnzimmer-wake-words" (
  lib.concatLists (
    lib.mapAttrsToList (id: m: [
      {
        name = "${id}.tflite";
        path = m.file;
      }
      {
        name = "${id}.json";
        path = manifest id m;
      }
    ]) models
  )
)).overrideAttrs
  (old: {
    # The wake words as spoken, for STT servers that strip them again
    # (services.linux-voice-assistant.wakePhrases).
    passthru = (old.passthru or { }) // {
      wakePhrases = lib.unique (lib.mapAttrsToList (_: m: m.phrase) models);
      models = lib.mapAttrs (_: m: { inherit (m) name phrase; }) models;
    };
    meta = (old.meta or { }) // {
      description = "Own microWakeWord models for \"Computer\" and \"Alexa\" in the living room, for Linux-Voice-Assistant";
      # Trained with wakesmith (PolyForm Noncommercial) on non-commercial
      # negative datasets: home use only.
      license = lib.licenses.unfree;
    };
  })
