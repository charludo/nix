# Duckling for Home Assistant

What a [Duckling](https://github.com/facebook/duckling) server reads in text (times, durations,
numbers, in many languages) as services, for scripts and voice intents that take what was said
as a wildcard ("Wie war das Wetter {wann}").

```yaml
duckling:
  url: http://127.0.0.1:8732
```

| Service         | Fields                           | Response                                         |
| --------------- | -------------------------------- | ------------------------------------------------ |
| `duckling.parse` | `text`, `dims` (default `time`), `language` | `status`, `entities`: Duckling's, as they are |
| `duckling.time`  | `text`, `past`, `language`       | `status`, `from`, `to`, `grain`; or `reason`      |

Both only respond (`response_variable`); `language` defaults to Home Assistant's.

`time` reads when a question is about as a stretch of time: "morgen" is the day, "um 4" the hour
from 4:00, "heute Abend" Duckling's interval. `grain` says how exactly it was said: Duckling's
(`hour`, `day`, `week`, …), `interval`, or `night`. A reader per language (`times/`, so far `de`)
fixes what Duckling gets wrong there:

- "heute Morgen um 4" is not tomorrow at 4 (Duckling's longest match is "morgen um 4");
- nights are 21:00-9:00, the one on now or the next ("heute Nacht"), the one before ("letzte
  Nacht"), the one after ("morgen Nacht"); Duckling's "heute Nacht" is today 0:00-4:00;
- a time a voice pipeline split ("um 6 30", "am 3 11") gets its punctuation back.

Duckling reads ahead: at 14:00, "um 4" is 16:00 and "am Samstag" the coming one. With `past`, it
is the latest time meant that has begun: 4:00 today, last Saturday. Not understood: `reason` is
`no time`, `vague time`, `no reader for <language>` or `duckling: <error>`.

## Tests

`tests/` reads against Duckling's answers recorded in `tests/duckling_de.json`; with
`DUCKLING_URL` set it asks that server and updates the recording. `tests_ha/` runs the services on
a real Home Assistant core with `duckling-example-exe` from `PATH`.
