{
  config,
  lib,
  pkgs,
  ...
}:
let
  e = config.hass.entities;
  inherit (config.hass.voice) sounds ttsEntity;

  known = builtins.toJSON (lib.mapAttrsToList (_: action: action.name) config.hass.scheduledActions);

  # The calendars whose reminders say where (`readLocation` in remembrance.nix).
  places = builtins.toJSON (
    lib.optional (config.hass.remembrance.settings.calendar.readLocation or false) "main"
    ++ map (c: c.name) (
      lib.filter (c: c.readLocation or false) (config.hass.remembrance.settings.calendars or [ ])
    )
  );

  soundUrl = path: "/local/sounds/${baseNameOf path}";

  # Alarms with a "Musik: <request>" line in their description wake up to
  # what mallard plays for it (`wake_playlist`; just "Musik": the default
  # playlist) instead of the chime, on the Sonos's Music Assistant player.
  musicPlayer = {
    ${e.media_player.living_room} = e.media_player.living_room_2;
    ${e.media_player.office} = e.media_player.office_2;
  };
  playlistOf = "${lib.ha.remembrance.jinja}{{ wake_playlist(description | default(\"\", true)) }}";
  # "Sanft" alarms (set as "Weck mich …") get louder every round; others
  # ring at one volume from the start.
  gentleOf = "${lib.ha.remembrance.jinja}{{ wake_gentle(description | default(\"\", true)) }}";
  # Timers and reminders play at the speaker's TTS announcement volume
  # (tts_relay), whatever it is set to now; music ducks under it.
  announceVolumes = lib.listToAttrs (
    map (r: lib.nameValuePair r.target r.volume) (lib.filter (r: r.volume != null) config.hass.ttsRelay)
  );
  announceVolume = "{{ ((${builtins.toJSON announceVolumes}.get(target) or 0.3) * 100) | round | int }}";
  # "Sanft": louder with time (seconds since the first round), whatever the
  # rounds' rhythm: chime +5 and music +0.03 every 10 s.
  elapsed = "((round | int(1)) - 1) * ${toString config.hass.remembrance.settings.ring.alarm.interval}";
  musicVolume = "{{ ([0.10 + 0.003 * ${elapsed}, 0.40] | min) if gentle else 0.30 }}";
  chimeVolume = "{{ ([20 + 0.5 * ${elapsed}, 50] | min) | round | int if gentle else 40 }}";
  musicRound = [
    {
      "if" = [
        {
          condition = "template";
          value_template = "{{ round | int(1) == 1 or gentle }}";
        }
      ];
      "then" = [
        {
          action = "media_player.volume_set";
          target.entity_id = "{{ target }}";
          data.volume_level = musicVolume;
        }
      ];
    }
    {
      "if" = [
        {
          condition = "template";
          value_template = "{{ round | int(1) == 1 }}";
        }
      ];
      "then" = [
        {
          "if" = [
            {
              condition = "template";
              value_template = "{{ playlist == ${builtins.toJSON lib.ha.remembrance.defaultWakePlaylist} }}";
            }
          ];
          "then" = [
            {
              action = "music_assistant.play_media";
              target.entity_id = "{{ player }}";
              data = {
                media_id = "{{ playlist }}";
                media_type = "playlist";
                enqueue = "replace";
              };
            }
          ];
          "else" = [
            {
              action = "mallard.play";
              target.entity_id = "{{ player }}";
              data = {
                query = "{{ playlist }}";
                enqueue = "replace";
              };
            }
          ];
        }
      ];
    }
  ];
  sound = {
    inherit (sounds) timer;
    inherit (sounds) reminder;
    alarm = sounds.alarmclock;
  };

  # Reminders that name a scheduled action are not read as reminders: the
  # action is announced instead (the automation runs it).
  remindersOf = ''
    ${lib.ha.remembrance.jinja}
    {%- set ns = namespace(items=[]) -%}
    {%- for item in spoken if not scheduled_action(item, ${known}) -%}
      {%- set ns.items = ns.items + [item] -%}
    {%- endfor -%}
    {{ ns.items }}
  '';
  scheduledOf = ''
    ${lib.ha.remembrance.jinja}
    {%- set ns = namespace(names=[]) -%}
    {%- for item in spoken -%}
      {%- set name = scheduled_action(item, ${known}) -%}
      {%- if name -%}
        {%- set ns.names = ns.names + [name] -%}
      {%- endif -%}
    {%- endfor -%}
    {{ ns.names }}
  '';
  # What a ring says (twice): the reminders as one text, then the actions.
  text = ''
    ${lib.ha.remembrance.jinja}
    {%- set reminder_text = erinnerungen(reminders, ${places}) if reminders else "" -%}
    {%- set action_text = aktionen(scheduled) -%}
    {{ [reminder_text, action_text] | select | join(' ') }}
  '';
  # After the second time: when the next reminder of the same occurrence
  # comes for each reminder that has one (`next_offset`: seconds before
  # the start; this one rang `offset` before it). Said once if every
  # reminder repeats after the same wait, else per reminder that repeats.
  again = ''
    ${lib.ha.remembrance.jinja}
    {%- set ns = namespace(waits=[], parts=[]) -%}
    {%- for t in reminders if t.next_offset is defined and t.next_offset is not none -%}
      {%- set wait = t.offset | default(0) | float(0) - t.next_offset | float(0) -%}
      {%- if wait > 0 -%}
        {%- set when = 'in ' ~ dauer(wait) if wait < 3600 else zeitpunkt((now() + timedelta(seconds=wait)).isoformat()) -%}
        {%- set ns.waits = ns.waits + [wait] -%}
        {%- set ns.parts = ns.parts + ['an ' ~ t.label ~ ' ' ~ when] -%}
        {%- set ns.when = when -%}
      {%- endif -%}
    {%- endfor -%}
    {%- if ns.waits | length == reminders | length and ns.waits | unique | list | length == 1 -%}
      Ich erinnere dich {{ ns.when }} erneut.
    {%- elif ns.waits -%}
      Ich erinnere dich {{ und(ns.parts) }} erneut.
    {%- endif -%}
  '';

  playSound = kind: extra: {
    action = "media_player.play_media";
    target.entity_id = "{{ target }}";
    data = {
      announce = true;
      media_content_id = soundUrl sound.${kind};
      media_content_type = "music";
    }
    // lib.optionalAttrs (extra != { }) { inherit extra; };
  };

  # Reminders: chime, the text; 5 s after the text has been said
  # (estimated: Pocket TTS says ~18 characters a second) the same again,
  # then when it comes next. Stops early once all of them were dismissed
  # in between (a reminder that timed out does not count).
  reminderTwice =
    let
      volume.volume = announceVolume;
      noneRinging = "ids | select('in', state_attr('binary_sensor.remembrance_ringing', 'items') | default([], true) | map(attribute='id') | list) | list | length == 0";
    in
    [
      {
        repeat.count = 2;
        repeat.sequence = [
          (playSound "reminder" volume)
          # A breather between the chime and the text.
          { delay.milliseconds = lib.ha.soundDurationMs pkgs sound.reminder + 1000; }
          {
            action = "media_player.play_media";
            target.entity_id = "{{ target }}";
            data = {
              announce = true;
              media_content_id = "media-source://tts/${ttsEntity}?message={{ (text ~ (' ' ~ again if repeat.last and again else '')) | urlencode }}";
              media_content_type = "music";
              extra = volume;
            };
          }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ repeat.first }}";
              }
            ];
            "then" = [
              {
                variables = {
                  ids = "{{ spoken | map(attribute='id') | list }}";
                  reading_ends = "{{ now().timestamp() + 1.5 + (text | length) / 18 + 5 }}";
                };
              }
              {
                # This soon after the round started, a reminder can only have left by a dismissal (limit: remembrance.nix).
                "if" = [
                  {
                    condition = "template";
                    value_template = "{{ ${noneRinging} }}";
                  }
                ];
                "then" = [ { stop = "dismissed"; } ];
              }
              {
                repeat.sequence = [
                  {
                    wait_for_trigger = [
                      {
                        trigger = "event";
                        event_type = "remembrance_dismissed";
                        event_data.reason = "dismissed";
                      }
                    ];
                    timeout = "{{ [reading_ends - now().timestamp(), 0.1] | max }}";
                    continue_on_timeout = true;
                  }
                  {
                    "if" = [
                      {
                        condition = "template";
                        value_template = "{{ wait.trigger is not none and wait.trigger.event.data.id in ids and ${noneRinging} }}";
                      }
                    ];
                    "then" = [ { stop = "dismissed"; } ];
                  }
                ];
                repeat.until = [
                  {
                    condition = "template";
                    value_template = "{{ wait.trigger is none }}";
                  }
                ];
              }
            ];
          }
        ];
      }
    ];

  areaToTarget = builtins.toJSON (lib.ha.voice.satelliteAreaToTarget config);
  allSpeakers = "${areaToTarget}.values() | unique | list";
  # The speakers of the given areas that have one.
  speakersOf =
    areas:
    "${areaToTarget}.items() | selectattr('0', 'in', ${areas}) | map(attribute='1') | unique | list";

  # The items that ring on the given speaker: those without a speaker of
  # their own (no areas, or areas without a speaker) and those with it.
  itemsOf = speaker: ''
    {%- set ns = namespace(here=[]) -%}
    {%- for item in items -%}
      {%- set own = ${speakersOf "item.areas"} -%}
      {%- if not own or ${speaker} in own -%}
        {%- set ns.here = ns.here + [item] -%}
      {%- endif -%}
    {%- endfor -%}
    {{ ns.here }}
  '';
in
{
  # Started by the automation below once per moment something rings, with
  # `items`: every item whose round started then, each with its `round`
  # (from 1). Each Sonos rings the items that belong to it
  # (`itemsOf`). Timers and alarms only ring (the chime, or an alarm's
  # music), every round; reminders also say what rang, all of them as one
  # text.
  hass.scripts.remembrance_ring = {
    alias = "Remembrance ring";
    icon = "mdi:bell-ring";
    mode = "parallel";
    fields = {
      items.selector.object = { };
    };
    sequence = [
      { variables.speakers = "{{ ${allSpeakers} }}"; }
      {
        repeat.for_each = "{{ speakers }}";
        repeat.sequence = [
          { variables.here = itemsOf "repeat.item"; }
          {
            "if" = [
              {
                condition = "template";
                value_template = "{{ here | length > 0 }}";
              }
            ];
            "then" = [
              {
                action = "script.turn_on";
                target.entity_id = "script.remembrance_ring_speaker";
                data.variables = {
                  target = "{{ repeat.item }}";
                  items = "{{ here }}";
                };
              }
            ];
          }
        ];
      }
    ];
  };

  hass.automations.remembrance_ring = {
    alias = "Remembrance: ring";
    mode = "parallel";
    trigger = [
      {
        trigger = "event";
        event_type = "remembrance_ringing";
      }
    ];
    action = [
      {
        action = "script.turn_on";
        target.entity_id = "script.remembrance_ring";
        data.variables = "{{ trigger.event.data }}";
      }
    ];
  };

  # One ring on one speaker (`target`), from remembrance_ring, for the
  # `items` ringing there: one chime per kind, the reminders as one text.
  # An alarm's music or gentle volume follow the first alarm.
  hass.scripts.remembrance_ring_speaker = {
    alias = "Remembrance ring (one speaker)";
    icon = "mdi:bell-ring";
    mode = "parallel";
    sequence = [
      {
        variables = {
          player = "{{ ${builtins.toJSON musicPlayer}.get(target, target) }}";
          timers = "{{ items | selectattr('kind', 'eq', 'timer') | list }}";
          alarms = "{{ items | selectattr('kind', 'eq', 'alarm') | list }}";
          spoken = "{{ items | selectattr('kind', 'eq', 'reminder') | list }}";
        };
      }
      {
        variables = {
          reminders = remindersOf;
          scheduled = scheduledOf;
          description = "{{ alarms[0].description if alarms else '' }}";
          round = "{{ alarms[0].round if alarms else 1 }}";
        };
      }
      {
        variables = {
          playlist = playlistOf;
          gentle = gentleOf;
          inherit text again;
        };
      }
      {
        action = "media_player.volume_mute";
        target.entity_id = "{{ target }}";
        data.is_volume_muted = false;
      }
      {
        "if" = [
          {
            condition = "template";
            value_template = "{{ timers | length > 0 }}";
          }
        ];
        "then" = [ (playSound "timer" { volume = announceVolume; }) ];
      }
      {
        "if" = [
          {
            condition = "template";
            value_template = "{{ alarms | length > 0 }}";
          }
        ];
        "then" = [
          {
            choose = [
              {
                conditions = [
                  {
                    condition = "template";
                    value_template = "{{ playlist != '' }}";
                  }
                ];
                sequence = musicRound;
              }
            ];
            default = [ (playSound "alarm" { volume = chimeVolume; }) ];
          }
        ];
      }
      {
        "if" = [
          {
            condition = "template";
            value_template = "{{ spoken | length > 0 }}";
          }
        ];
        "then" = reminderTwice;
      }
    ];
  };

  # Snoozed during a music wake-up: pause the music; the next ring starts
  # the playlist again, quietly.
  hass.automations.remembrance_snooze_music = {
    alias = "Remembrance: pause wake-up music on snooze";
    mode = "queued";
    trigger = [
      {
        platform = "event";
        event_type = "remembrance_snoozed";
        event_data.kind = "alarm";
      }
    ];
    action = [
      { variables.description = "{{ trigger.event.data.description }}"; }
      {
        variables = {
          playlist = playlistOf;
          speakers = "{{ ${speakersOf "(trigger.event.data.areas | default([]))"} or ${allSpeakers} }}";
        };
      }
      {
        condition = "template";
        value_template = "{{ playlist != '' }}";
      }
      {
        action = "media_player.media_pause";
        # The speakers' Music Assistant players.
        target.entity_id = ''
          {%- set ns = namespace(players=[]) -%}
          {%- for speaker in speakers -%}
            {%- set ns.players = ns.players + [${builtins.toJSON musicPlayer}.get(speaker, speaker)] -%}
          {%- endfor -%}
          {{ ns.players }}
        '';
      }
    ];
  };
}
