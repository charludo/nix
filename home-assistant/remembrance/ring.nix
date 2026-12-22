{
  config,
  lib,
  pkgs,
  ...
}:
let
  e = config.hass.entities;
  inherit (config.hass.voice) sounds soundUrls ttsVolume;

  known = builtins.toJSON (lib.mapAttrsToList (_: action: action.name) config.hass.scheduledActions);

  places = builtins.toJSON (
    lib.optional (config.hass.remembrance.settings.calendar.readLocation or false) "main"
    ++ map (c: c.name) (
      lib.filter (c: c.readLocation or false) (config.hass.remembrance.settings.calendars or [ ])
    )
  );

  musicPlayers = lib.listToAttrs (map (s: lib.nameValuePair s.sonos s.player) config.hass.speakers);
  playerOf = speaker: "${builtins.toJSON musicPlayers}.get(${speaker}, ${speaker})";
  playlistOf = "${lib.ha.remembrance.jinja}{{ wake_playlist(description | default(\"\", true)) }}";
  gentleOf = "${lib.ha.remembrance.jinja}{{ wake_gentle(description | default(\"\", true)) }}";
  announceVolume = lib.ha.voice.announceVolume config "target";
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
  text = ''
    ${lib.ha.remembrance.jinja}
    {%- set reminder_text = erinnerungen(reminders, ${places}) if reminders else "" -%}
    {%- set action_text = aktionen(scheduled) -%}
    {{ [reminder_text, action_text] | select | join(' ') }}
  '';
  # `offset` and `next_offset`: seconds before the start.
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

  playSound = kind: volume: lib.ha.voice.playSound "{{ target }}" soundUrls.${kind} volume;

  reminderTwice =
    let
      noneRinging = "ids | select('in', state_attr('binary_sensor.remembrance_ringing', 'items') | default([], true) | map(attribute='id') | list) | list | length == 0";
    in
    [
      {
        repeat.count = 2;
        repeat.sequence = [
          (playSound "reminder" announceVolume)
          {
            delay.milliseconds =
              lib.ha.soundDurationMs pkgs sounds.reminder + 1000 - lib.ha.voice.playbackStartMs;
          }
          {
            action = "tts_relay.speak";
            data = {
              entity_id = "{{ target }}";
              message = "{{ text ~ (' ' ~ again if repeat.last and again else '') }}";
              volume = ttsVolume;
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
                  window_ends = "{{ now().timestamp() + 5 }}";
                };
              }
              {
                # The limit can't have passed yet, so no ringing item means a dismissal.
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
                    timeout = "{{ [window_ends - now().timestamp(), 0.1] | max }}";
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
  speakersOf =
    areas:
    "${areaToTarget}.items() | selectattr('0', 'in', ${areas}) | map(attribute='1') | unique | list";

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
  # Rings only on the speakers that are satellite output relays (tts_relay
  # routes with an area), for consistency; items without such a speaker ring on all.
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
                target.entity_id = e.script.remembrance_ring_speaker;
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
        target.entity_id = e.script.remembrance_ring;
        data.variables = "{{ trigger.event.data }}";
      }
    ];
  };

  hass.scripts.remembrance_ring_speaker = {
    alias = "Remembrance ring (one speaker)";
    icon = "mdi:bell-ring";
    mode = "parallel";
    sequence = [
      # Nix sorts variables keys: a variable reading another goes in a later step.
      {
        variables = {
          player = "{{ ${playerOf "target"} }}";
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
        "then" = [ (playSound "timer" announceVolume) ];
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
            default = [ (playSound "alarmclock" chimeVolume) ];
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

  hass.automations.remembrance_snooze_music = {
    alias = "Remembrance: pause wake-up music on snooze, stop it on dismiss";
    mode = "queued";
    trigger = [
      {
        trigger = "event";
        event_type = "remembrance_snoozed";
        event_data.kind = "alarm";
      }
      {
        trigger = "event";
        event_type = "remembrance_dismissed";
        event_data = {
          kind = "alarm";
          reason = "dismissed";
        };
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
        variables.players = ''
          {%- set ns = namespace(players=[]) -%}
          {%- for speaker in speakers -%}
            {%- set ns.players = ns.players + [${playerOf "speaker"}] -%}
          {%- endfor -%}
          {{ ns.players }}
        '';
      }
      {
        "if" = "{{ trigger.event.event_type == 'remembrance_snoozed' }}";
        "then" = [
          {
            action = "media_player.media_pause";
            target.entity_id = "{{ players }}";
          }
        ];
        "else" = [
          {
            action = "media_player.media_stop";
            target.entity_id = "{{ players }}";
          }
        ];
      }
    ];
  };
}
