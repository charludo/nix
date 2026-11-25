# Wake word — v7 plan

Goal: a v7 recipe per word that beats v5 (live) and v6 on catching tries, especially with TV/music on, without
more false wakes — then deploy the best run.

## What v6 taught

- **Room noise was missing in all of v6.** v5's local `mww.py` patch (room background as augmentation noise,
  `WAKESMITH_EXTRA_NOISE`) was lost when the v6 servers were set up; the setting was silently ignored. Restored, it is
  the biggest lever: Alexa +4–5 tries, Charlotte over TV +2.
- **The labels missed tries.** Repeats in a burst had no label of their own, and some moments were never offered. The
  label QC round (qc9, 322 clips, plus follow-up qc9b with every try marked) found 73 new tries (26 on test days) and
  39 mentions; every model's numbers changed with it.
- **No gain:** bigger models (M, L), 40k steps (hotter: more saturated false wakes), more seeds (picking from 16 ≈ 8),
  rebalancing alone, night negatives (night false wakes were already ~0; kept anyway).
- **Cloned voices** hurt Alexa without room noise, and help with it.

## Data (data-v7, `ws2/v6/make_v7.py`)

v6's data with night negatives, plus everything from the label QC, training days only:
- new tries (qc9 labels; qc9b points replace those clips' labels) as positives;
- negatives and noise-pool files that hold a new try or a mention removed;
- qc9 "no try" moments as new negatives, cut tight around the model peak (e.g. "Alexander", "aus", the assistant's
  replies), both words;
- weighting over all recorded positives: Marie ×3, Charlotte ×1.5 (the extra half: tries with media on first);
- tries with media on get no added background noise (local `mww.py` patch).

## Recipe (fixed)

S model, 20k steps, weight averaging, negative weight 8 (16 from `v7h` on), room echo (`house_rirs`), room noise; patched `mww.py`
(room noise + media exemption, model args) checked on every server.

## Arms (8 runs each, per word)

| Arm | Cloned voices |
|---|---|
| `v7` | none |
| `v7p` | positives only |
| `v7pn` | positives and sound-alike negatives |

## Results so far and the rest of the round

- `v7` (no clones) is the best Alexa arm; on Computer the three are equal. Overall arm: `v7`.
- `v7h` = `v7` at negative weight 16: tries equal, cooler (thresholds ~0.01 lower, fewer false wakes in the best runs)
  → weight 16 stays.
- Next, one arm at a time (8 runs per word):
  1. `v7nh`: cloned voices' negatives only, weight 16;
  2. weight 32 on the winner of `v7h` / `v7nh`;
  3. the best of the three once more as M (pointwise 96, first conv 48) at 40k steps;
  4. the overall winner (S or M): 16 more runs per word;
  5. the best single run per word is the deployment candidate (model files + threshold prepared, deploy by hand);
     next week all models are re-tested on fresh days.

## Evaluation

- All 6 labelled test days (140 h), labels incl. qc9/qc9b; per run: threshold for ≤ 0.1 false wakes/h, then raised
  while the tries stay; arm medians, twofold swap, best run.
- Standard table (`ws2/v6/results.py`): v5 (live, at its live threshold), v6 (v6 reference: Alexa `v6se-c8`,
  Computer `v6cne-c19`), then the v7 rows. Window stays 5 (no slower wakes).
- In a week: fresh recordings, label, compare all models on the new days.
