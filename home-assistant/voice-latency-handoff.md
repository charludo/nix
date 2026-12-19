# Voice latency: handoff (state 2026-12-16)

The goal is that the reply is audible on the living-room Sonos as soon as Home Assistant has it.

On Dec 9–15 the median from the last word to the first audible reply was **966 ms**, p90 1946 ms
(`dec09-15-r3`). About 650 ms of that comes after HA has the reply:
- Pocket TTS's leading silence: ~250 ms;
- the Sonos clip start: ~300 ms;
- HA's MP3 stream: ~80 ms.

The full breakdown is in `~/Projekte/voice-training-pipeline/docs/history/latency/REPORT-2026-12-15.md`, and the
baseline method is in `BASELINE-2026-12-15.md` next to it.

## Deployed (Dec 15, ~18:38)

| Item | Where | State |
|---|---|---|
| P1: trim Pocket's leading silence (−35 dB, 30 ms pre-roll, cap 600 ms) | `pkgs/by-name/pocket-tts-german-wyoming/trim-silence.patch`, `vms/SRV-VOICE.nix` (`POCKET_TTS_TRIM_SILENCE_DB`) | live. Journal `trim_complete` shows ~220 ms trimmed (median). |
| P2: `async_action` on TV hell/dunkel, Botty start/stop and 4 zone intents | `home-assistant/` intents | live. TV hell/dunkel no longer chime on error (accepted). |
| tts_relay on branch `feat/latency` | flake input `hass-tts-relay?ref=feat/latency` (lock 7ed0474) | live, with both new options **off** |

**Not yet measured cleanly.** On Dec 15 a batch transcription was running on SRV-VOICE, which made STT ~10× and
Pocket 2–5× slower and hid every gain:
- results `dec15-{pre-load,load,opts-on,opts-off}.jsonl`;
- report `~/Projekte/voice-training-pipeline/docs/history/latency/MEASURE-2026-12-15-load.md`.

The clean before/after measurement of P1+P2 is still open.

## tts_relay options (branch feat/latency in ~/Projekte/hass-tts-relay; stack main → … → feat/speak → feat/latency)

- **`request_wav` (nix `requestWav`): leave off.**
  - It asks HA for WAV replies.
  - It was built on a wrong assumption: the owner reports that Sonos converts WAV to MP3 anyway.
  - It also made the satellite fetch an unknown-length WAV, so LVA's "finished", and with it the LED, ran long.
- **`live_duck` (nix `liveDuck`): off; the experiment failed in its current form.**
  - At the wake word it starts a live MP3 announcement stream of the duck clip and splices the reply into it.
    That was WAV first, then MP3 (encoder ~0.1 s).
  - Deployed with the owner's ear: the reply came ~1.5 s after the LED.
  - Fallbacks: a 3 s delivery watchdog, 409 on a second GET, and 60 s addressability.

## Why live_duck lags: Sonos keeps ~18 kB of a live stream

Probe run `dec16b` (7 variants, from the HA VM):

| Variant | Sent → audible |
|---|---|
| 48 kbit/s live | 2.9 s |
| 128 kbit/s live | 1.1 s |
| 320 kbit/s live | ~0.47 s (eof→close proxy) |
| plain clip (today's path), start | **0.22 s** |

So lag ≈ 18 kB / byte rate:
- **Burst then drain** (a 20 s burst, then hold) doesn't help: Sonos refills its 18 kB and stutters.
- **The eof→close time** of the HTTP stream equals the acoustic lag, which makes it a cheap proxy.
- **MP3 can't beat the clip:** even at 320 kbit/s it's 0.45 s plus ~0.1 s for the encoder.

## The aborted research (Dec 16, stopped by the owner, to resume)

Candidates still open (full brief: `~/Projekte/voice-training-pipeline/docs/history/latency/SONOS-RESEARCH-BRIEF-2026-12-15.md`):
1. **A stream that idles:** start it at the wake word (ducks the music), send nothing, then burst ≥ 18 kB of the
   reply at once. Does Sonos resume at once without restarting the clip? Does the music stay ducked while the
   stream is starved, and for how long?
2. **Bytes that count but don't play:** MP3 frame padding, junk the decoder resyncs over, HTTP chunk extensions,
   so 18 kB holds ~0.1 s of audio.
3. **Formats with a high byte rate:** WAV at 48 kHz stereo (192 kB/s → ~95 ms if the buffer counts bytes), and
   24-bit. Also explain why the deployed WAV live stream lagged ~1.5 s.
4. **Fixing the reply URL early:** HA's TTS stream URL exists before the text when TTS input streams. Start the
   reply clip at the wake word and let it block until bytes arrive. How does that combine with ducking?
5. **Anything else:** another Sonos API (e.g. AVTransport), buffer hints, a smaller-buffer path.

What exists:
- **Probe code:** branch `sonos-probe` in `~/Projekte/voice-training-pipeline` (not merged), `vtp latency
  sonos-probe` / `sonos-probe-analyze`. It covers MP3 at 48/128/320, burst, idle-then-burst, MP3 padding, chunk
  extensions, unchunked with a huge Content-Length, and WAV at 48 kHz stereo 16/24-bit and 24 kHz mono.
- **dec16c:** all 10 variants played (`320-idle2+5`, `48-idle2+5`, `320-idle0+3`, `48-pad816-realtime`,
  `48-ext816-realtime`, `wav48k2ch-realtime`, `wav24k1ch-realtime`, `48-len-realtime`, `320-idle2+30`,
  `320-idle2+20-clip@6`). **Not analysed.**
  - The server logs are complete.
  - The analysis needs the satellite room recording covering 2026-12-16 ~08:00. It may have been fetched with the
    M0 data since; otherwise fetch it before it rotates out.
- **dec16d:** stopped after 4 of 10 variants (`wav48k2ch-realtime`, `wav48k2ch24bit-realtime`, `48-idle2+5`,
  `320-idle2+5`). Re-run the full list.
- **Results:** `~/Projekte/voice-training-pipeline/data/results/latency/sonos-probe/{dec16a..d}`. dec16a failed
  (the Sonos subnet can't reach the hub).

## dec16c/dec16d analysed (Dec 16)

Both runs were on Dec 15 at ~21:05 local and are covered by the room recording. Reports:
- dec16c: `sonos-probe/dec16c/report.txt`;
- dec16d: printed only, because its plan has no `ended` (the analyser raises a KeyError on a partial run).

| Variant | Result |
|---|---|
| WAV 48 kHz stereo 16-bit, live | **135–144 ms** sent→audible (2 runs), buffer ~30 kB = 0.15 s. dec16d stuttered (4 dips, longest 621 ms), and the Sonos hung up 0.47 s before the end. |
| WAV 48 kHz stereo 24-bit | Sonos hung up after 3.7 s, nothing audible: unsupported. |
| WAV 24 kHz mono 16-bit | 399 ms (20 kB). Lag ≈ 20–30 kB / byte rate, so WAV counts bytes too. |
| MP3 idle from byte 0 (`320-idle0+3`) | Player sounds **56 ms** after the first bytes (proxy), audible 178 ms in the room. One sample. Duck not measurable (no music). |
| MP3 idle after 2 s of carrier (`+5`) | 320: 459 / 1039 ms; 48: 1.3–2.6 s, stutters. No better than plain live. |
| Idle 20 s / 30 s | The Sonos hangs up (broken pipe on resume). |
| Clip over a live stream | Ends the stream (broken pipe). |
| MP3 frame padding | Sonos resets the connection after 0.9 s: dead. |
| HTTP chunk extensions | 2.9 s, the same as plain 48: wire bytes don't count. Dead. |
| Unchunked, huge Content-Length | 2.4 s, then a re-GET with Range: dead. |

The analyser's 48-ext816 row (−5.8 s) is a misdetection; use its eof→close.

**Two candidates beat the 0.22 s clip start:**
- **A:** a live WAV at 48 kHz stereo 16-bit (~140 ms). Risk: stutter with only 0.15 s buffered.
- **B:** a stream opened at the wake word that sends nothing until the reply (~60–180 ms). Open questions:
  - Does the music duck while the stream idles?
  - When does the Sonos hang up (somewhere between 5 and 20 s)?

**Still unexplained:** the deployed WAV `live_duck` lagged ~1.5 s. Was HA's WAV 24 kHz mono, plus the duck clip ahead of it?

## dec16e/dec16f (Dec 16, 09:45–09:49, classical music on the Sonos)

The HA VM's root disk was full (`/nix` 15 of 18 GB). The probe ran from `/run/user/1000` (tmpfs) with
`XDG_CACHE_HOME` there too. The beep detector rarely finds the beep under music, so latencies come from the eof→close
proxy and the room level.

| Variant | Result |
|---|---|
| plain clip | Start 223 ms, music ducked after 100 ms: the reference holds. |
| WAV 48 kHz stereo, live | eof→close 156–159 ms (3 runs now). The beep was 236 ms behind, with **stutter: 4 dips, longest 2.0 s**. Not usable. |
| idle from byte 0, MP3 320 / WAV 48 kHz | Resume→sound **54–62 ms** (four runs), 125 ms once. |
| idle 8 s | Works (59 ms). |
| idle 12 s / 16 s | **The Sonos hangs up exactly 10.0 s after the GET** if no byte has arrived. |

**The music goes quiet while the stream idles.** The room level falls from about −20 to about −50 dBFS within
0.3 s of the play call and stays there until the bytes come. The Sonos mutes the music for an idle announcement
rather than ducking it.

**Conclusion: candidate B works.** At the wake word, open an announcement stream and send nothing, which silences
the music. Send the reply when it exists: it sounds ~60 ms after its first bytes, against 223 ms for a clip.
The 10 s limit needs a fallback:
- a timer that sends the reply as a plain clip after ~9 s; or
- finding out (next probe) whether a few bytes of silence before 10 s reset the timer, e.g. `idle 8 + 20 ms
  silence + idle 8`. That needs a new probe mode.

The duck clip, the WAV variant and `request_wav` are not needed for B.

## dec16g: a single byte every 5 s doesn't keep the stream alive (Dec 16, 10:28)

New probe mode `320:idle:0:N:ka5`: during the idle, the stream's next single byte every 5 s, as its own HTTP
chunk. It is uncommitted in the `sonos-probe` checkout.

| Variant | Sonos hangs up |
|---|---|
| `320-idle0+12` (control) | 10.01 s after the stream starts |
| `320-idle0+12-ka5` | 10.01 s, 2 ms after the second byte |
| `320-idle0+16-ka5` | 10.01 s |
| `320-idle0+25-ka5` | 10.01 s |

So the limit is a fixed 10 s from the GET to something the player wants. Bytes on the connection don't reset it.
Next guesses:
- **Decodable audio:** one complete silent MP3 frame (~26 ms) every ~5 s. It plays a blip of silence and then
  starves. Does the timer reset, and does the music stay muted?
- **A clip fallback in tts_relay:** if the reply isn't there ~9 s after the wake word, let the idle stream go and
  play the reply as today's plain clip. Most replies come well within 9 s; the latency data has no wake-word time,
  so this isn't counted yet.

## dec16h: silent MP3 frames don't keep it alive either (Dec 16, 10:49)

Mode `:kfN`: a whole silent MP3 frame (960 bytes, no bit reservoir, decodes on its own) every N seconds of the idle.

| Variant | Sonos hangs up |
|---|---|
| `320-idle0+12-kf5` (2 frames) | 10.08 s |
| `320-idle0+25-kf5` (2 frames) | 10.10 s |
| `320-idle0+25-kf3` (3 frames) | 10.12 s |

The limit stays at ~10 s; each frame moves it by only ~30–40 ms. It looks like the player must start real playback
(perhaps fill a start buffer) within 10 s of the GET. Feeding silence in real time would avoid that, but brings
back the 18 kB live-buffer lag.

**Decision basis for `live_duck` B:**
- an idle stream from the wake word;
- the reply as its first bytes;
- **fallback:** if no reply by ~9 s after the GET, drop the stream and play the reply as a plain clip.

## dec16j: a waiting stream takes over a live stream cleanly (Dec 16, 11:01, music on)

Design: a live silence stream from the wake word, then at `stt-end` a waiting stream played over it, which gets
the reply as its first bytes. Probe mode `48:rt:idle@4+G`: a live 48 kbit/s stream, and at 4 s a 320 kbit/s
stream played over it that idles G s from its own GET and then bursts. G was 0.01, 0.3 and 1 s, twice each.

| | All 6 runs |
|---|---|
| play call → the Sonos's GET of the new stream | 72–77 ms |
| reply bytes → sound | **57–62 ms**, the same as a fresh stream |
| old stream | kept playing until the reply bytes arrived (closed 0.1 / 0.4 / 1.1 s after the play call) |

Room level, in 50 ms steps after the play call: the old stream's sound stops ~50–100 ms after the call, although
its connection stays open until the reply bytes come. The room then falls from ~−25 dB (ducked music plus the
live stream) to −35…−46 dB (music muted) until the reply sounds. **The music never comes back up at the switch.**

## dec16l: an idle stream starts only once it has ~18 kB (Dec 16, 11:26, music on)

Mode `:xN`: after the idle, the rest at N× real time instead of at once. Each variant ran twice; the two runs
agreed within 5 ms.

| Variant | Sound after the first bytes | Bytes by then |
|---|---|---|
| 96 kbit/s, at once | 65 ms | (all) |
| 96 kbit/s, real time | 1.40 s | 16.8 kB |
| 96 kbit/s, 3× real time | 0.50 s | 18 kB |
| 320 kbit/s, real time | 0.45 s | 18 kB |

**HA's reply MP3** is 24 kHz mono, ~88 kbit/s. Timed from the hub via `tts_get_url` + `tts_proxy`, 4 replies:
- first kB after 100–155 ms;
- 18 kB after 320–400 ms;
- then ~75 kB/s, about 7× real time.

Passed through unchanged, the Sonos would sound ~60 ms after the 18th kB, so ~390 ms after TTS starts. The
reply format decides how much audio 18 kB is:
- **HA's MP3 at 88 kbit/s:** 1.6 s of audio, reached at ~330 ms.
- **MP3 at 320 kbit/s, 48 kHz:** 0.45 s, reached at ~170 ms (estimate), plus the encoder.
- **WAV at 48 kHz stereo, 16-bit:** 94 ms, reached right after the first chunk (estimate). Live WAV stuttered when
  paced in real time, but at ~7× the Sonos should stay well ahead.

## dec16m: WAV at 48 kHz stereo starts in 60 ms at Pocket's pace (Dec 16, 11:44, music on)

After a 3 s idle, the rest at 7× real time (Pocket's rate through HA). Two runs each; they agreed within 2 ms.

| Format | Sound after the first bytes |
|---|---|
| MP3 96 kbit/s, 24 kHz (≈ HA's reply) | 241 ms |
| MP3 320 kbit/s, 48 kHz | 105 ms |
| **WAV 48 kHz stereo, 16-bit** | **60 ms** |
| WAV 96 kHz stereo | the Sonos hung up at the first bytes: unsupported |

The estimate is close − resume − audio length. Any stall would have made it longer, so the 60 ms also means no
stutter. The Sonos took the WAV at only ~2.7× real time (1.3–1.5 s for 3.65 s of audio), which bounds its
read-ahead but keeps it well ahead of playback.

**Format for the waiting stream: WAV at 48 kHz stereo, 16-bit.** tts_relay converts HA's reply (any format) with
ffmpeg, the way `convert_to_wav` already does. The satellite keeps its own format. Estimate for a real reply:
- HA's first kB after ~110 ms;
- plus ffmpeg's decode;
- plus 60 ms;
- ≈ 200 ms after TTS starts, against ~390 ms for MP3 passed through.

**Is `stt-end` early enough?** Yes. Full gain (~160 ms against the clip) needs the reply's first bytes ≥ ~75 ms
after the play call. Dec 9–15, STT_END→TTS_END alone:
- median 54 ms, p10 15 ms, p90 228 ms;
- questions: median 25 ms.

Pocket's first chunk and HA's MP3 encoder come on top. An earlier signal (the STT server's endpoint decision,
~55 ms before `stt-end`, or a VAD pause ~160 ms before) would need a custom Wyoming event, and it only helps
replies faster than ~75 ms.

## WAV announcements were silent on the Sonos; fixed (Dec 16, 12:05–12:20)

LED test: `assist_satellite.announce` of the same Pocket text as MP3 and as HA's WAV
(`tts_get_url` with `preferred_format: wav`):
- The satellite reported "finished" 132–323 ms after the audio length for MP3, and 409–498 ms for WAV, so WAV is
  ~0.33 s later.
- **The WAVs made no sound:** tts_relay relays announcements to the Sonos, and passed HA's streamed WAV on
  unchanged. Its header says zero samples, which Sonos plays as silence.
- The header rewrite (`bdf3477`) only applied with `request_wav`. The room check (music on) was unusable.

**Fix (tts_relay `feat/latency`):**
- `a028940` sends every WAV for a Sonos (replies, relayed announcements, `speak`) through the WAV view with the
  "unknown length" header. Tests cover the announcement case and fail without the fix.
- `a5f142a` removes `request_wav`.

The nix side (uncommitted in this worktree): `requestWav` removed from the module and `voice.nix`; the
`hass-tts-relay` lock bumped to `a5f142a`; evaluated on SRV-HOMEASSISTANT. **Rerun the LED test after the deploy,
with the music off.**

## WAV on the satellite: the LED ran ~0.5 s long; cause is mpv's probe (Dec 16, 13:00–14:00)

- **Fix `a6b426c` (deployed 13:00):** after it, WAV announcements play on the Sonos.
- **Room, music off:** the satellite's "finished" came +221/+244 ms after the end of sound for MP3, and
  +636/+754 ms for WAV.
- **Not LVA's 0.9 s duration fallback:** mpv knows the WAV's duration correctly after ~0.7 s.
- **mpv starts a streamed WAV ~0.4 s later than an MP3** (hub, `ao=null`, real Pocket replies): 565–681 ms
  against 180–195 ms after the request. Its default lavf probe waits for bytes that only arrive as Pocket makes
  them. With `demuxer-lavf-probesize=1024` the WAV starts after 260–283 ms; MP3 and FLAC are unaffected.
- **Patch** `pkgs/by-name/linux-voice-assistant/reply-probe-size.patch`:
  - a `probe_size` parameter on the player, 1 KiB for `tts_player` only, so music streams keep mpv's default;
  - unit tests extended;
  - the x86_64 build passes, and the satellite config carries the patch;
  - not deployed.
- **HA's WAV streams fine:** header after 10 ms, then PCM at Pocket's pace. The Sonos threshold (18 kB at 48 kHz
  stereo = 4.5 kB of HA's 24 kHz mono WAV, 94 ms of speech) is reached 83–100 ms after the request. MP3 passed
  through reaches 18 kB only after 324–404 ms.
- **Estimate for the waiting announcement fed with HA's WAV:** audible ~150–160 ms after TTS starts.

**Decided:** tts_relay asks HA for WAV for Sonos routes whatever the satellite names (the Voice PE's FLAC
included). That replaces `convert_to_wav`. Whether this is the default for Sonos routes or an option is still
open.

## WAV for Sonos deployed; measured `dec16-wav` (Dec 16, from 14:31:28)

Deployed:
- tts_relay `20bf1e0`: Sonos routes always get WAV, and `convert_to_wav` is removed;
- LVA `reply-probe-size.patch`;
- `liveDuck = false`.

29 activations, owner's test commands; `vtp latency compare dec09-15-r3 dec16-wav`:
- **TTS_END→audible:** 583 → **378 ms**;
- **total:** 966 → **648 ms** (p90 1946 → 1198).
- By kind: questions −295, other −292, timers −135. Acks −6 (a chime file, unaffected).

The 378 ms is Pocket's first bytes (~90) + reaching 18 kB of 24 kHz mono WAV (~55) + a fresh announcement's start
(~220). The new `live_duck` removes the last part and inflates the WAV to 48 kHz stereo; estimate
**~150–200 ms**.

Owner's notes (lower priority than `live_duck`):
- The end-of-speech detection feels very aggressive now; maybe relax it slightly later. `last_to_decision` median
  is 177 ms.
- "Setze folgendes auf meine Einkaufsliste": the acknowledgement chime ends too early now. Earlier timing tweaks
  for this intent may no longer be needed with WAV and the other improvements; check whether they can go.

## New `live_duck` ready (Dec 16, evening)

tts_relay `feat/latency` `20bf1e0..edb2493`, 180 tests, `nix flake check` passes:
- **`3c88b6d`:** pcm module, 16-bit WAV → 48 kHz stereo with linear interpolation.
- **`414c3ae`:** a waiting WAV announcement at the first of `STT_VAD_END`/`STT_END`, which the reply joins.
  - Fallbacks: no GET within 3 s of the play call; no reply 9 s after the GET; conversion failure.
  - Not while another satellite still ducks the target.
  - A join ended by a new run or `stop` drops the stale reply.
- **`0f7385b`:** rule sounds decoded once and kept in memory (path + mtime); configured sounds at setup.
- **`08b6417`:** no ffmpeg needed for `live_duck`.
- **`edb2493`:** texts; the label is now "Keep the speaker ready for the reply".

Review gate (Sonnet): 2 bugs (a join race; a hang when the connection drops in `prepare`) and 4 smaller items,
all fixed with tests. Never tried on a real Sonos yet.

Hass worktree: the lock is at `edb2493` and `liveDuck = true`. The chime files with leading silence over 10 ms
were trimmed (11 of 20; error 373 → 5 ms). Expected `TTS_END → audible`: ~150–200 ms, against 378 ms with WAV
alone. Measure with `vtp latency run dec17-liveduck --since <deploy>` and compare with `dec16-wav`.

## `live_duck` measured on the wire and in the room (Dec 16, 15:55)

tcpdump on the HA VM (Sonos 192.168.24.202 ↔ :8123) plus LVA's journal and the room recording, 12 spoken
replies:

| | Median |
|---|---|
| STT_END → the Sonos's GET of the waiting announcement | ~70 ms (59–80) |
| TTS_END → first reply bytes | ~50 ms (11–90) |
| first bytes → 18 kB | 3–10 ms |
| first bytes → the Sonos ends the connection − audio length (start-delay proxy) | 50–60 ms |
| first bytes → audible in the room (+12 dB) | ~70 ms (44–118) |
| **TTS_END → audible** | **~120 ms** (it was 378 ms with WAV alone) |

**`vtp latency run` measures it wrong (342 ms).** `acoustic.reply_onset` searches only after the satellite's
`tts_speaking` event. With `live_duck`, the Sonos sounds before the satellite starts its own (inaudible) copy, so
the tool takes a later syllable. Fix: search from TTS_END (or the transcript), not from `tts_speaking`.

**Chimes didn't join**, for two reasons:
1. No ffmpeg on HA's PATH. Fixed on the nix side: `ffmpeg.ffmpeg_bin` in the tts_relay module, deployed 15:44.
2. `local_file()` rejected `www/sounds`, a symlink into the Nix store, because it checked the resolved path.
   Fixed in tts_relay `3eb1b10` (lexical normalisation; `..` is still blocked; test added). Not deployed yet.
   This also made mirrored chimes silent on the satellite.

## Latency measurement corrected; end-of-speech next (Dec 16, evening)

`vtp` placed activation WAVs on the wall clock via LVA's wake-sound line, assuming an 80 ms lag. Room-recording
cross-correlation shows the real lag is **289 ms median (190–526)**, confirmed independently. Effect: every run
before the fix understates `last_to_decision` and overstates `tts_end_to_audible` by ~220 ms; `total` is
unaffected.

Fixes:
- **voice-training-pipeline branch `latency-align`** (`89e9fcc` `b63d75f` `034f677`, not merged):
  - alignment order: `audio_start` from the logger, then room cross-correlation, then the wake sound (lag
    0.288);
  - docs: `docs/history/latency/ALIGNMENT-2026-12-16.md`.
- **The logger records `audio_start`** (`pkgs/by-name/lva-activation-log`, not deployed).

Corrected medians (`dec16-wav-r2` → `dec16-liveduck-r2`), absolute values good to about ±50 ms:
- `last_to_decision`: 378 → 385 ms;
- `tts_end_to_audible`: 176 → **128 ms**;
- `total`: 648 → 628 ms.

**End of speech is now the largest stage (~380 ms).** The owner notices early cut-offs in very short pauses
"recently".

Suspect: `--turn-reask-every 0.096`, since Nov 29.
- Commands that end on a re-ask after an undecided answer: 0.6 % before Nov 29 (n=2550), **5.0 %** for Nov 29 –
  Dec 15 (n=1723).
- The Nov 29 replay could not see cut-offs, because its recordings end at the live cut.
- A retro "speech after the cut" check from activation WAVs was too noisy (controls 30 %).

Next:
- `endpointing-trace.patch` (`wyoming-parakeet-npu`) logs every Smart Turn answer (score, silence, first/again)
  and "Speech resumed" after an ask. Built; SRV-VOICE uses it; not deployed.
- With the logger's `audio_start`, a cut can be placed exactly in the activation WAV, and speech right after it
  can be counted.

## ~290 ms of audio transport before the STT server (Dec 16, 17:00–17:40)

Room recording (Silero) against the STT trace ("Smart Turn … after 0.13 s of silence"):
- the first silent sample reaches SRV-VOICE **288–295 ms** after the last word ends in the room;
- the server's own decision takes ~130 ms on top (0.128 s of silence plus inference);
- so "last word → decision" ≈ 420 ms is mostly transport.

Hop by hop (tcpdump on HA and SRV-VOICE, 3 commands at 17:23):
- **HA forwards** each satellite packet to SRV-VOICE within ~1 ms (Wyoming chunks of 10 ms; no buffering in
  the pipeline). The LAN is negligible.
- **Wi-Fi:** ping HA→satellite RTT 5.7 ms average (max 22).
- **Satellite → HA:** two packets every 64 ms at the real-time rate (LVA sends `data` and `data2`, 2 channels,
  64 kB/s). The 1 s pre-roll arrives as a 20 ms burst.
- **⇒ the ~280 ms arise on the satellite before sending.**
- **PipeWire there:** quantum 1024 @ 48 kHz; LVA's stream 512 @ 16 kHz (fragsize 2048). At most ~50 ms.
- **LVA's audio thread** uses ~10 % CPU, so it isn't a processing backlog.
- **The logger's `audio_start`** is ~320 ms late because `pw-record` writes to a pipe through stdio buffering
  (8 KiB ≈ 256 ms). It isn't usable as an anchor until it's fixed (e.g. `stdbuf`/unbuffered output, or reading
  with a known latency).
- **Pending:** the `soundcard` probe on the satellite (LVA's interpreter, 512 frames, per-block arrival times
  against the room recording) shows whether the pulse input path is the delay.

Endpointing note: a questioning "Uhrzeit?" got Smart Turn 0.228 and ran into the 0.6 s fallback, ~0.5 s slower
than a statement.

## CORRECTION: the old room recordings were ~200 ms early; new gapless recorder (Dec 16, 18:01)

The old recorder named each file with `date` and only then started `pw-record`. The first sample came ~200 ms
(per file 190–550 ms) after the name, so **every room-based time today was too early by that much.** That
inflated "last word → …" and deflated "… → audible". The Sonos FIN proxy measures when the Sonos finished
reading, not when the sound came out, and was calibrated against the same biased files.

New `pkgs/by-name/room-recorder` (deployed 18:01):
- one continuous `soundcard` process;
- each file named by its first sample's capture time from PulseAudio's latency report;
- gapless (600.003 s apart);
- closes the open file on SIGTERM.

True values (3 commands, 18:55–18:56, `live_duck` on, new room recording):

| | Strahler an (chime) | Uhrzeit? | Wetter 23:40 |
|---|---|---|---|
| last word → server has the silence | 71 ms | 39 ms | 71 ms |
| last word → server decision | 224 | 192 | 224 |
| decision → TTS_END | 100 | 49 | 124 |
| TTS_END → audible on the Sonos | 180 | 261 | 266 |
| **last word → audible** | **504** | **502** | **614** |

So:
- **The transport microphone → STT server is ~40–70 ms**, not 290. Endpointing is the 128 ms deliberate wait
  plus ~25 ms of inference.
- **The Sonos side (TTS_END → audible) is the largest stage at ~180–270 ms.** Of that, TTS_END → first bytes is
  ~50 ms; the rest is inside the Sonos.
- Comparisons within the old files (WAV vs `live_duck`, same bias) keep their direction. Their absolute values
  don't hold.
- **`vtp` room alignment** (branch `latency-align`) is right for files from 18:01 on. Older files are biased by
  ~200 ms (per file). The `dec16-*-r2` absolutes inherit that.
- **The Sonos probe constants** ("sounds 60 ms after the bytes") need re-measuring against the new recorder.

## Sonos re-measured against the new recorder (Dec 16, 19:40 and 20:12)

Probes `dec16n` (normal settings) and `dec16o` (Trueplay, EQ and everything else the app offers turned off):

| | dec16n | dec16o |
|---|---|---|
| plain announcement: play call → audible | 400 ms | 406 ms |
| waiting WAV, x7: beep bytes → audible (beep 0.5 s into the audio) | 688 / 700 | 688 / 696 |
| MP3 320 live: beep bytes → audible | 671 | 675 |
| waiting WAV: first bytes → the Sonos starts reading (FIN proxy) | 60 / 63 | 59 |

- **The Era 100 has a fixed ~200 ms acoustic output delay after it starts reading.** It's the same for every
  format and serving method, and Trueplay/EQ don't change it.
- So a reply's TTS_END → audible (~260 ms) is ~50 ms (HA/Pocket to the first bytes) + ~60 ms (Sonos start) +
  ~150–200 ms (Sonos output). `live_duck` already removed everything on the serving side.

The real chain now (Dec 16 evening): last word → audible **~0.5–0.6 s**, against ~0.95 s on Dec 15. What's left:
- the Sonos output delay, ~200 ms, fixed;
- the endpointing wait, 128 ms (topic 1, later);
- STT, intent and TTS start, ~150 ms.

## How to resume

1. **Clean baseline of P1+P2 first:** with both options off and no batch job on SRV-VOICE or the hub, a day of
   normal use. Then `vtp latency run dec16-clean --since … --until …` and `vtp latency compare dec09-15-r3
   dec16-clean`, plus `vtp stt e2e` once (in voice-training-pipeline).
2. **Analyse dec16c:** `vtp latency sonos-probe-analyze dec16c` (branch `sonos-probe`). The eof→close proxy alone
   ranks the variants even without the room recording.
3. **Done: dec16e/f** (see above). Next probe: whether a few bytes before the 10 s limit keep an idle stream alive
   (new probe mode).
4. **If a variant beats the 0.22 s clip start:** build it into `live_duck` (tts_relay `feat/latency`). Then an
   on/off A/B over a few days, measured with `vtp latency run|compare`.
5. **Order of the other options** (report): skip the duck clip when idle (−30–100 ms); a forecast cache (−200 ms
   on forecast questions); profile remembrance's timer path.

## Running probes safely (lessons)

- **Run them from the HA VM** (`ssh home-assistant`; its login shell is fish, so wrap in `bash -c`). OPNsense
  blocks the Sonos subnet (192.168.24.x) from reaching the hub (192.168.50.x).
  - Copy `src`, `config` and `data/secrets/ha-e2e-token` (0600) to `~/vtp-probe`.
  - Then `sudo nixos-firewall-tool open tcp 8765`.
  - Run with `nix shell --impure --expr 'with (builtins.getFlake "nixpkgs").legacyPackages.x86_64-linux; [
    (python3.withPackages (p: [ p.numpy ])) ffmpeg-headless ]' --command env VTP_ROOT=$HOME/vtp-probe PYTHONPATH=src
    python -m vtp latency sonos-probe --run <name> --host 192.168.24.103 [variants…]`.
  - Never `nix copy` unsigned paths to the VM.
- **Always clean up afterwards:** `sudo nixos-firewall-tool reset`, copy the results to the hub, `shred -u` the
  token, `rm -r ~/vtp-probe`.
- **Probes play sound** (~3–5 min, volume 35): only with the owner's go, no voice commands during the run.
- **Never measure latency while a batch job runs** on SRV-VOICE (STT and Pocket share 4 vCPUs) or on the hub.
- **Sonos speakers:** Living Room is an Era 100 at 192.168.24.202 (the Office one is .203); `/tools.htm` is
  disabled.
