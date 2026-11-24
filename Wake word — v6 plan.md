# Wake word — v6 plan

Goal: fewer false wakes during TV, and better recall for Marie, on top of v5's recipe:
- weight averaging;
- 20k steps;
- room noise;
- negatives weighted ×8;
- window 5.

These changes are independent of collecting more training or test material.

## 3. Synthetic Marie (and Charlotte)

- Problem:
  - Marie has 9 Computer test tries.
  - In training she is a few dozen real clips, each copied about 5×. The model sees her voice, but not her variation.
- Plan:
  - Clone her voice with Pocket TTS from a handful of clean tries plus ordinary speech from the room recordings, with her OK.
  - Generate about 2,000 positives per word: varied pace, emphasis, distance and noise, and phrases with command continuations ("Computer, Licht aus").
  - Same for Charlotte at about half the amount, so the model doesn't lean towards Marie.
  - Generate the same voices saying confusable words and sentences, as negatives. Otherwise "Marie's voice" itself becomes a wake cue.
- Check: Marie's tries on the test days stay the headline number. Charlotte's must not drop.
- Risk: cloned voices sound cleaner than the satellite mic. Run them through the same augmentation (room noise, RIRs) as all synthetic clips.
- Decided (Nov 23): Marie agreed. The clones go into wakesmith's synthetic pool (next to Piper and Pocket), not into the real positives, so the ~5× weight stays on real recordings. References: approved tries from the training days, TV and Sonos off. Needs Kyutai's gated voice-cloning weights (`kyutai/pocket-tts`).

## 5. Automatic hard-negative mining

- Problem: hard negatives so far come from hand-labelled live rounds. That's slow, and it only covers moments a deployed model already woke on.
- Plan, per round:
  1. Score all room audio outside the test days with the current pick and 2–3 other strong runs.
  2. Every peak ≥ 0.5 that has no wake word in the Parakeet transcript (±4 s) and is more than 10 s from any labelled try becomes a negative candidate.
  3. Only the uncertain ones go to a labelling page: transcript contains a near-variant (Kompott, Alexander…), or there's no transcript at all.
  4. Train, rescore, repeat. Two rounds per v6 batch.
- Guard: never mine from the test days. Cap the share of mined clips per day, so one loud evening doesn't dominate.

## 6. A larger model

- Today:
  - wakesmith's fixed microWakeWord MixedNet: first conv 32 filters, four blocks of 64 pointwise filters, kernels [5] [7,11] [9,15] [23], stride 3;
  - 62 KB file;
  - `tensor_arena_size` 30000 hard-coded in the manifest.
- The architecture is hard-coded in `wakesmith/mww.py` (`MODEL_ARGS`). Plan:
  - Patch it, like the trainer patch: an env var `WAKESMITH_MODEL_ARGS` overriding the defaults. The torch port supports neither residual connections nor repeated blocks, so only filter counts and kernel sizes.
- Arms, 8 runs each, everything else as v5 ×8:
  - **M (wider):** pointwise 96,96,96,96; first conv 48. About 2× the compute.
  - ~~**L (wider):** pointwise 128,128,128,128; first conv 64. About 4×.~~ Dropped (Nov 23).
  - Control: v5 ×8 itself, rerun with 8 new seeds on v6 data.
- Latency: same kernel sizes and stride, so the same receptive field and the same 30 ms step. Detection is not delayed, it only costs more compute per step.
- Before deploying an arm, on the satellite:
  - measure inference time and CPU;
  - set a real `tensor_arena_size` in the manifest (measured, not the 30000 default).

## 7. Real room acoustics

- Problem: augmentation uses generic room impulse responses. The claps (`house_rirs`) were too rough to use.
- Plan:
  1. Measure the living room: a log sine sweep from a speaker at 4–6 spots where people talk from (sofa, table, door, kitchen side), recorded by the satellite's own mic.
  2. Deconvolve to impulse responses, which also captures the mic's colouring.
  3. Add them to the augmentation next to the generic RIRs, about 50/50.
- Check: an arm with and without them, same seeds otherwise. Most of the effect should show on distant tries, which the test days have few of. Note per try whether it was said from far away.

## 8. Evaluation (applies to all of the above)

- Picks are made on one set of days and reported on a separate, untouched one. v5's winners were best-of-16 on the same days they were measured on.
- Hold back at least one TV evening from training as a test day.
- Report:
  - median and worst run per arm;
  - Marie and Charlotte separately;
  - false wakes during TV separately from other false wakes.

## Order and size (decided Nov 23)

- **New material:** room recording Nov 17 07:28 – Nov 23 10:00, labelled in round live8 (954 clips) plus a check round (mined candidates and a background spot check, 200 clips). The 28 "mentions" of live8 are discards.
- **Split:**
  - training: everything v5 trained on, plus Nov 17, 18, 20, 21, 23;
  - selection (pick and threshold, never trained on): v5's test days, room day 1 + Nov 13–15;
  - report (never trained on, final numbers only): Nov 19 + Nov 22. Both speakers, both words, 7 of the 13 live false wakes.
- **Mining (5):** once, with the 8 models scored for live8, before the round. Clear candidates are used unheard, unclear ones only after the check round. No second mining round: the reverse check before the pick covers it.
- **One round, 8 runs per arm and word, on two CCX63 (one per word):**
  - control (v5 recipe on data-v6);
  - +synthetic voices;
  - +synthetic voices, M model.
- Room RIRs (7) later, as an extra arm against the winner. Measured Nov 23 (phone as speaker, 7 spots: desk, coffee maker, table head, entrance, kitchen counter, both sofa seats; RT60 ~0.7 s): `voice-pipeline/wakeword/rir/irs/`.
- **Pick:** per run, the threshold for ≤ 0.1 false wakes/h on the selection days (window 5). Then a reverse check on the page: negatives the top runs score ≥ 0.9 on, and their wakes on unlabelled moments.
- **Report:** on Nov 19 + 22, against v5 as deployed. Includes TV vs other false wakes, from HA's media history (`live8/media_history.tsv`).
- Runbook and scripts: `voice-pipeline/wakeword/ws2/v6/`.
