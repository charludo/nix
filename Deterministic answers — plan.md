# Deterministic answers — plan

**Status (Dec 11): idea only; nothing built.** We'll come back to it later.

Goal: answer the questions people usually send to the LLM conversation agent, but quickly and deterministically, from a German parser built like Duckling and mallard. Anything it doesn't claim falls through to the LLM.

## Why this is a good fit

- These questions draw on closed vocabularies (weather conditions, currencies, units, ingredients, places) combined with time and quantities. That's exactly what the Duckling pattern does well.
- This is a new project, a sibling of mallard, not part of it. Mallard's index, resolve and ranking layers exist to match against a music library. Most of these domains have no library: they fill slots, then compute an answer or look it up.
- What carries over from mallard:
  - the Duckling layout: per dimension, `Types.hs`, `Rules.hs` (language-independent), `DE/Rules.hs` and `DE/Corpus.hs` with positive and negative corpora;
  - "dimensions own their knowledge": each value table lives in its dimension, and the words for it live in `DE/`;
  - "render says values": each dimension says its own values in German, and that is how the answers get spoken.
- We'll write our own German rules rather than depend on what Duckling ships.

## Duckling today (checked in mallard's `.#duckling-src`, Dec 11)

| Dimension | German rules |
|---|---|
| Time, TimeGrain, Duration | yes |
| Numeral, Ordinal | yes |
| Distance, Volume | yes |
| Email | yes |
| Temperature | **no** |
| AmountOfMoney | **no** |
| Quantity | **no** |
| PhoneNumber, Url, CreditCardNumber | no German rules, but they're largely language-independent |

Duckling's German time parsing is good ("übermorgen früh", "am Wochenende", "heute Abend"), so reuse or port it rather than starting from scratch.

## Domains

Our deployment already handles climate, timers, calendar, shopping lists and relative device control well. Weather is the gap.

### Weather (first)

- HA's built-in `HassGetWeather` only reports current conditions (my understanding; check before relying on it). It can't answer forecast questions such as "Regnet es morgen?", "Brauche ich heute Nachmittag einen Schirm?" or "Wie ist das Wetter morgen in München?"
- **Dimensions:**
  - weather condition (Regen, Schnee, Gewitter, windig…);
  - measure (temperature, rain chance, wind);
  - time (from Duckling);
  - place (see below).
- German temperature rules are needed: "wärmer als 20 Grad", "unter null".
- **Answer:** the time range and condition are checked against `weather.get_forecasts`, then rendered as e.g. "Morgen um 15 Uhr regnet es mit 70 %".
- Related: `dwd-proxy` already exists in this repo for radar.

### Place

- **Parsing:** the parser recognises the place phrase, a preposition plus a name ("in München", "auf Sylt", "am Gardasee"). With no place given, use the HA `home` zone.
- **Lookup:**
  - Preferred: an offline GeoNames index built at build time. `cities15000` plus the German alternate names gives about 30k places, with no network and no rate limit.
  - Ambiguous names ("Frankfurt", "Neustadt") rank by population, unless a disambiguator such as "Frankfurt an der Oder" is given.
  - Fallback: Nominatim for anything GeoNames misses (lakes, regions, villages). Its policy allows 1 request per second and requires an identifying User-Agent. Cache its results.
- GeoNames also has a timezone column, which the time zone and sun questions below need.

### Currency ("wie viel sind 20€ in Yen?")

- **Currency dimension:** ISO codes, symbols and German names.
- **Ambiguous names:** "Kronen" (SEK, DKK or NOK) and "Dollar" (USD, CAD or AUD) need a default, overridden by an adjective ("schwedische Kronen", "kanadische Dollar").
- **Amounts:** "20 Euro 50", "1,5 Mio.", "zwanzig Euro", "€20".
- **Rates:** the ECB's daily reference XML (free, no API key, about 30 currencies), fetched once a day.

### Unit conversion ("wie viel sind 14 Kubikmeter in Litern?")

- **Unit dimension:** the table has a physical quantity (volume, mass, length…) and a factor to SI as columns.
- Conversion is arithmetic, with no rules per unit pair. Mismatched quantities ("Liter in Meter") are refused cleanly.
- **German forms:**
  - plurals and case endings (Liter/Litern, Meter/Metern);
  - compound units (Kubikmeter, Quadratkilometer, km/h, Stundenkilometer);
  - numbers: "anderthalb", "dreiviertel", "1,5".

### Kitchen ("wie viel sind 2 Tassen Mehl in Gramm?")

- **Ingredient dimension** with a density column, which converts volume to mass.
- **Densities:** the FAO/INFOODS density database (free). Curate about 50 kitchen staples: Mehl, Zucker, Puderzucker, Reis, Butter, Milch, Honig, Haferflocken…
- **Tasse:** 125–150 ml in old German recipes, 250 ml metric, 237 ml US. Pick a default and say it in the answer: "eine Tasse (250 ml) Mehl sind etwa 130 g".
- **Other measures:** EL and TL (15 and 5 ml) go in the unit table. Refuse Prise and Messerspitze rather than guess.
- **Precision:** answers are approximate ("etwa") and rounded. Flour varies by about 20% between sifted and packed.

## More candidates (each reuses a dimension above)

**Time:**
- Date questions: "Welcher Wochentag ist der 3. Oktober?", "Wie viele Tage bis Weihnachten?", "Welche KW haben wir?", "Wann ist Ostern 2027?" Easter is a formula, and the moveable feasts follow from it.
- Holidays:
  - public holidays per Bundesland: a static table plus the Easter formula;
  - school holidays: published years ahead, refreshed at build time.

**Place:**
- Time zones: "Wie spät ist es in Tokio?", "Wie viel Uhr ist es in New York, wenn es hier 15 Uhr ist?"
- Sun and moon: "Wann geht morgen die Sonne unter?", "Wann wird es dunkel?", "Ist heute Vollmond?" Pure calculation, no API.

**Ingredient:**
- Nutrition: "Wie viele Kalorien hat eine Banane?" The ingredient table gains nutrient columns, from the Bundeslebensmittelschlüssel (BLS) or USDA FoodData Central.
- Recipe scaling: "Rezept für 6, ich brauche es für 4: wie viel sind 300 g Butter?"
- Oven settings: Ober-/Unterhitze to Umluft (minus about 20 °C), Fahrenheit, Gasstufe. These are values of a small oven-mode dimension.

**Numbers:**
- Calculator: "17 Prozent von 240", "Wurzel aus 2", "Trinkgeld 10 Prozent auf 84 Euro", "3/8 als Dezimalzahl".
- Random: dice, coin, "Zahl zwischen 1 und 100".

**Curated facts** (keep the table small):
- A Wikidata subset built at index time: countries, capitals, populations, currencies, dialling codes, highest mountains, longest rivers. It shares country values with currency and place.
- Spelling: "Wie schreibt man Rhythmus?" is mostly speech rendering, letter by letter or with the German spelling alphabet. A word list from a Wiktionary dump settles whether the word exists.

**Stays with the LLM:**
- open questions, advice, chit-chat, summaries;
- recipes from scratch;
- follow-ups that need conversational context. "und übermorgen?" is borderline: it's feasible if the last intent's values are kept.

## Shape

- **One project.** Its dimensions: time (from Duckling), place, weather condition, money, unit, ingredient, quantity. Money and quantity share numbers and units.
- Weather, currency, kitchen and the other domains are small sets of intents over those dimensions.
- **HA integration:**
  - a custom conversation agent or intent handler that runs before the LLM;
  - HA's LLM agents have a "prefer handling commands locally" option (my understanding; check it);
  - anything not claimed falls through to the LLM.
- **Negative corpora matter as much as positive ones.** The parser must reliably say "not mine": a confidently wrong deterministic answer is worse than handing over to the LLM.

## Open questions

- First version: forecast questions only, or replace `HassGetWeather` entirely?
- Forecast source: HA's `weather.get_forecasts` (whichever integration we use) or DWD directly?
- Order after weather: currency, units and kitchen are probably cheapest next, since they share numbers and units.
