# Voice pipeline — trace Nov 20

Data: satellite activation log and WAVs (Nov 10–20, 510 activations), LVA journal, the Parakeet journal on SRV-VOICE and the HA journal on SRV-HOMEASSISTANT, joined per command by timestamp. Clocks agree within about 10 ms. Periods:

- **v4**: Nov 12 14:47 → Nov 17 11:33.
- **v5**: Nov 17 11:33 → now (v5 wake words, cutoff 0.95 for both).

Each WAV was replayed offline with Parakeet (same onnx model, CPU) twice:

- **live window**: the audio from detection + `listening` up to the transcript, which is what the server received;
- **full**: from 1.5 s before detection, with token timestamps, which shows what was actually said and where the wake word ends.

Scripts and data: `/tmp/claude-1000/-home-charlotte-Projekte-nix/f72c0a55-c305-44b8-9a3e-2129394ce4a7/scratchpad/` (`trace.py`, `onset.py`, `onset.json`, `data/trace.json`).

## a) Where the time goes

Medians for the v5 period, 124 runs:

| Stage | Median | Tail |
|---|---|---|
| Wake → audio stream starts (chime) | 0.14 s | flat |
| Stream → end of speech (user talking + endpointing) | 1.59 s | p90 3.2 s |
| End of speech → transcript (NPU) | 0.07 s | p90 0.12 s |
| Transcript → HA | 0.01 s | — |
| closest_intent match | 45 ms | p90 **0.49 s**, max **0.83 s** |
| HA conversation (hassil + intent handler) | 0.13 s | p75 **1.22 s**, p90 **1.81 s** |
| Reply → TTS start | 6 ms | — |

STT, endpointing and TTS are fast and unchanged. The slow cases come from three places.

1. **HA cold path: +1.2 to 2 s on the first command after a break.** The time is spent inside `conversation.async_converse` to the default agent, after closest_intent has matched. It doesn't depend on the intent: "Uhrzeit", "Strahler an" and "nicht verstanden" are all affected. It depends on how long HA has been idle before the command:

   | Gap before the command | Commands | Slow (>0.9 s) |
   |---|---|---|
   | < 1 min | 156 | 7 |
   | 1–5 min | 23 | 2 |
   | 5–30 min | 49 | 10 |
   | > 30 min | 63 | **52** |

   It is not swap (the HA VM has no swap and `VmSwap` is 0). It also doesn't line up with closest_intent's registry-driven rebuilds (11 of 71 slow commands follow one). The likely cause is the default agent's lazy rebuild. `_async_clear_slot_list` drops the slot lists, the fuzzy gazetteer and the intent cache on any entity add or remove (`EVENT_STATE_CHANGED` with old or new state None), and on registry, area and floor events. The next command then rebuilds all of them. **Not yet proven**: setting `homeassistant.components.conversation: debug` logs "Clearing slot lists" and the rebuild, which would confirm it. This is not new: it was already there on Nov 12–14 (p90 1.6 s). It is just the largest single delay.

2. **Music by artist: closest_intent takes 0.8 s, then a further 1.2–2.4 s in HA.** The `{mass_artist}` list is large, and an artist that isn't in the library gets fuzzy-mapped to a wrong one. On Nov 19, 19:12–19:13, "Alexander Borodin" → "Alejandro Ruiz" three times, "Borodin" → "wRadion" and "Bruckner" → "JT Bruce". STT was right every time.

3. **Retries.** These dominate how slow it feels. For example, setting the alarm on Nov 19 took six attempts from 06:21:43 to 06:22:27.

## b) Why STT got worse

> **Correction (same day):** the v5 models are not the cause. Replaying the same recordings through the Nov 12, v4 and v5 models gives identical detection times (paired median difference 0.000 s for Alexa). The "+0.1 s later" below compared different utterances and was noise. v5 only fires more often: on the audio recorded since Nov 17 it catches 89 of 94 Alexa activations, against 77 for v4 and 49 for the Nov 12 model. The STT server wasn't changed either (last restart Nov 15).
>
> **What cuts the audio** (measured per command: the cut points that STT and HA logged, laid over full-context transcripts of the recordings with word timestamps):
>
> - **The stream itself is complete.** The server receives everything from the start of the stream, with 40–85 ms of transport lag.
> - **Front: a fixed deaf window of about 0.3 s after the wake word.** The detector fires 0.12–0.20 s after the word ends, and LVA then waits 0.137 s for the wake sound before it streams. This has not changed since before Nov 10.
>   - Alexa commands with a cut start rose from 16 % (Nov 11–15) to 27–28 % (Nov 15–20). For Computer it stays at 4–8 %.
>   - 13 of the 17 recent ones start before the detection even fires: "Alexa" and the command run together.
> - **Why now:** the old models mostly didn't wake on such run-on speech. On those 17 activations, the Nov 12 and v4 models (at their effective thresholds) fire on only 8; v5 fires on all 17. Pauses after "Alexa" also shrank: under 0.2 s went from 3–8 % to 21 %. Run-on attempts used to get no reaction at all; now they get a reaction with a clipped command.
> - **Back: server endpointing cuts 2–6 % of commands in every period.** The endpointing changes on Nov 11, 14 and 15 are not the cause.

The rate of failed genuine commands rose from 35 % to 51 %. All of the rise is in **Alexa**:

| | v4 | v5 |
|---|---|---|
| Alexa, failed / genuine | 40/101 (40 %) | **43/68 (63 %)** |
| Computer, failed / genuine | 29/94 (31 %) | 4/24 (17 %) |
| Alexa share of activations | 52 % | **76 %** |

Parakeet itself is unchanged: the replay gives the same transcripts as the live run. The audio it receives is what changed.

1. **The command reaches STT without its German context, so short commands come out in other languages.** Examples: "aus" → "Out.", "Obrigado"; "Uhrzeit" → "What side?", "Well let's sign."; "Strahler aus" → "house.", "One of those.", "Narba was". Other outputs: "Zim volt", "Ale legaluszy", "Válamhoz". In the full replay these are mostly right: "Alexa aus.", "Alexo, Uhrzeit.", "Alexa Strahlhaus". This accounts for about 17 of the 43 Alexa failures. It is the effect parked in the ToDo on Nov 15, and it now fires much more often because nearly every command uses Alexa.

2. **The command starts before the stream does.** People run straight on after "Alexa" (median gap 0.24–0.32 s), and the stream only starts 0.14 s after detection.
   - The v5 Alexa model fires about 0.1 s later after the word than v4: +0.09 s against −0.03 s after the last wake-word token, on 64 and 101 commands. The difference is noisy, but it points the same way as the next numbers. Computer is unchanged (+0.05 against +0.06).
   - Alexa commands whose first word starts before the stream: 32 % on v4, 39 % on v5. For Computer it is 8 % on both.
   - Results: "Wie ist das Wetter in dreieinhalb Stunden" → "besser in dreieinhalb Stunden"; "Wecker für 8.30" → "für 8.30 Uhr morgens"; "Alexa Strahler aus" → an empty transcript. About 10 commands came back empty although someone spoke, and the empty result reproduces offline from the same window. The server isn't at fault there: the remaining audio really is just a fragment.

3. **More false wakes on Alexa:** 26 of 94 Alexa activations in v5 against 11 of 112 in v4. Most are TV or YouTube: "local commander", "anti aircraft system", "Logistik", "LKWs transportieren". STT transcribed these correctly, but in the log they look like misrecognitions. The 0.95 cutoff in HA is lower than v4's effective one (0.97 for Alexa).

4. **Not STT, but counted as STT failures:**
   - "Wecker für 8.30 Uhr morgens." → "Ich habe keine Uhrzeit verstanden."
   - "Wie ist das Wetter in den nächsten sieben Tagen?" (three times) → WeckerStellen.
   - "Sieben Tage Wetter?" → a 168-hour timer.
   - "Wie lange geht der Timer?" → TimerStellen.

## What would fix it

1. **Send the wake word to STT too**: the Nov 15 ToDo item, now the main lever. LVA sends about 1 s of pre-roll ahead of the stream, and the server strips a leading "Alexa"/"Computer" (including variants like "Alexo", "Alexe", "Erlängere"). That fixes (b1) and (b2) together. A quick partial step is `--listen-during-wake-sound`, which saves 0.12 s. On Nov 15 that alone was about even, but the v5 Alexa timing makes it more valuable now.
2. **Alexa cutoff**: raise it towards 0.97 against the TV false wakes. Check the effective threshold in `preferences.json`.
3. **HA cold path**: confirm with conversation debug logging. If it is the slot-list rebuild, find what adds or removes entities when idle (remembrance timer sensors? Music Assistant players?). Alternatively, warm the agent after invalidation, for example with a periodic dry-run `conversation.process` or a closest_intent hook.
4. **Intents**: "8.30" times, "nächste sieben Tage" weather, and a minimum artist score, or "not in library" instead of the nearest artist.

## Implemented (Nov 20, not deployed)

- **Satellite** (`home-assistant/satellite/default.nix`):
  - `--listen-during-wake-sound`: the wake sound goes to the dummy card, so waiting for it only cost 0.137 s.
  - `sttPreRoll = 1.0`: LVA patch `stt-pre-roll.patch`. Every stream starts with 1 s from before the detection; streams without a wake word start with 1 s of silence instead.
- **SRV-VOICE**: `--wake-pre-roll`/`--wake-word`, taken from the satellites' configs (patch `wake-word-pre-roll.patch`).
  - The wake word is stripped by sound and position, falling back to "the last long word before the detection" (handles "Letzter" and "Annexe").
  - Endpointing ignores the pre-roll: the command must start after it, and Smart Turn only judges the audio after the detection.
  - An empty transcript is retried once with 0.2 s of leading silence.
- **Replay** (CPU, base Parakeet v3; live runs Ultra on the NPU):
  - Pre-roll length on commands since Nov 15: 1.0 s is best. With 0.3/0.5 s, the tail of the wake word turns into junk words ("Wechseln, Timer …", "Hexe, wie ist …").
  - End-of-speech timing is unchanged: mean +11 ms, 8 commands slower and 9 faster by more than 0.1 s.
- **Needs** "Sprechpausen-Erkennung" set to relaxed in HA. With aggressive (0.25 s), HA's VAD hears "Alexa" as the start of the command and cuts 76 of 278 replayed commands.
- **Deploy order**: SRV-VOICE and the satellite together. A server expecting pre-roll on streams without one strips the first long word that ends within the first 1.05 s (position fallback); a satellite sending pre-roll to an old server gets the wake word in its transcripts.

## HA cold path: found (Nov 20, after the deploy)

The 1–2 s on the first command after a break is the **hourly `mass-slot-lists` run**. It calls `conversation.reload` every time, even when nothing changed, and HA's default agent then rebuilds its slot lists and intents on the next command (debug log: "Cleared intents for all languages" at 11:51:33, the second the sync finished). Since Nov 10:

| | Commands | Slow (>0.9 s) |
|---|---|---|
| a sync ran since the previous command | 70 | **65** |
| no sync since the previous command | 224 | 8 |

Fix: the sync writes the file and reloads only when the lists changed.

## Slot lists, matching, intents (Nov 20, not deployed)

- **Artists** come from track and album credits (`hass.massSlotLists.artistSources`, default `[ "track" "album" ]`; `author`/`narrator` are available). MA's artist listing returned only album artists and audiobook authors and narrators: Borodin, Bruckner and Dvořák (credited on tracks only) were missing, and 76 book people were in. No priority between track and album artists: closest_intent takes the closest name of all.
- **closest_intent speed**: slot values are normalised once, scored in rapidfuzz's C loop (`process.extractOne`) and cached per slot text. Music commands: 350–590 ms → 3–20 ms, with the same results on all 313 transcripts since Nov 10. Diacritics are ignored for slot values ("Antonin De Roaque" → Antonín Dvořák).
- **Intents**: "Wie ist das Wetter in den nächsten sieben Tagen" and "Sieben Tage Wetter" → WetterWoche, "Wie lange geht der Timer" → TimerRestzeit; "Wecker für 8 30 Uhr" (closest_intent turns "8.30" into "8 30", which Duckling can't read) → remembrance repairs it to "8:30".
- Replay of all 313 transcripts, old against new: 7 commands change, all fixed (the four above, plus Borodin ×2, Bruckner and Dvořák); the other 306 route identically.

## Pre-roll marker (Nov 20, not deployed)

The phone app sends no pre-roll, and SRV-VOICE treated its streams like the satellite's: "Spiele Musik von Alexander Borodin" lost "Spiele" (position fallback). HA passes no client information to Wyoming STT (only the language), so the satellite now writes a marker over the first 64 samples of its pre-roll (±1–2 of 32768, inaudible). The server does pre-roll endpointing and wake word stripping only for streams that start with it; everything else is transcribed and endpointed as is. HA passes satellite audio unchanged (no gain or noise suppression configured).

Replay of six recordings (CPU): with the marker, the same results as before; without it, nothing is stripped, and streams starting at the command keep their first word.

**Deploy the satellite first, then SRV-VOICE.** An old server ignores the marker. A new server treats an old satellite's streams like a phone's, so "Computer" alone ends the command.
