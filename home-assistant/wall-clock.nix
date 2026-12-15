{ config, ... }:
let
  # Only alerts with this prefix are touched; the clock's own automations stay.
  prefix = "r-";

  # Paused timers are absent (the clock can't pause). Ringing items are kept
  # until dismissed, which cancels them. Items without areas ring everywhere.
  want = ''
    {%- set room = integration_entities('echo_wall_clock') | map('area_id')
                   | select | first | default(none) -%}
    {%- set ns = namespace(out={}) -%}
    {%- for i in remembrance.get('items', [])
          if room is none or not i.areas or room in i.areas -%}
      {%- set at = i.ends_at if i.kind == 'timer' else i.next_ring -%}
      {%- set live = i.state == ('running' if i.kind == 'timer' else 'scheduled') -%}
      {%- if i.state == 'ringing' -%}
        {%- set ns.out = dict(ns.out, **{'${prefix}' ~ i.id: {'keep': true}}) -%}
      {%- elif live and at and as_datetime(at) > now() + timedelta(seconds=2) -%}
        {%- set ns.out = dict(ns.out, **{'${prefix}' ~ i.id: {
          'kind': i.kind, 'at': at, 'label': i.label or ""}}) -%}
      {%- endif -%}
    {%- endfor -%}
    {{ ns.out }}'';

  # 2 s tolerance: timers are set by duration, so they drift by milliseconds.
  toSet = ''
    {%- set shown_at = dict(zip(shown.alerts | map(attribute='alert_id'),
                                shown.alerts | map(attribute='at'))) -%}
    {%- set ns = namespace(out=[]) -%}
    {%- for id, w in want.items() if not w.get('keep') -%}
      {%- set cur = shown_at.get(id) -%}
      {%- if cur is none
            or ((as_datetime(cur) - as_datetime(w.at)).total_seconds() | abs) > 2 -%}
        {%- set ns.out = ns.out + [dict(w, id=id,
              seconds=((as_datetime(w.at) - now()).total_seconds() | round(0, 'ceil') | int))] -%}
      {%- endif -%}
    {%- endfor -%}
    {{ ns.out }}'';

  toCancel = ''
    {{ shown.alerts | map(attribute='alert_id')
       | select('match', '${prefix}') | reject('in', want.keys() | list) | list }}'';

  setAlert = kind: data: {
    conditions = "{{ repeat.item.kind == '${kind}' }}";
    sequence = [
      {
        action = "echo_wall_clock.set_${kind}";
        data = {
          alert_id = "{{ repeat.item.id }}";
          label = "{{ repeat.item.label }}";
        }
        // data;
        continue_on_error = true;
      }
    ];
  };
in
{
  hass.echoWallClock.enable = true;

  hass.scripts.wall_clock_mirror = {
    alias = "Wanduhr: Remembrance spiegeln";
    description = "Bringt die Wanduhr auf den Stand von Remembrance (Timer, Wecker, Erinnerungen).";
    icon = "mdi:clock-time-four-outline";
    mode = "queued";
    sequence = [
      {
        condition = "template";
        value_template = "{{ integration_entities('echo_wall_clock') | count > 0 }}";
      }
      {
        action = "remembrance.query";
        response_variable = "remembrance";
      }
      {
        action = "echo_wall_clock.list_alerts";
        response_variable = "shown";
      }
      { variables.want = want; }
      {
        variables = {
          to_set = toSet;
          to_cancel = toCancel;
        };
      }
      {
        repeat = {
          for_each = "{{ to_cancel }}";
          sequence = [
            {
              action = "echo_wall_clock.cancel_alert";
              data.alert_id = "{{ repeat.item }}";
              continue_on_error = true;
            }
          ];
        };
      }
      {
        repeat = {
          for_each = "{{ to_set }}";
          sequence = [
            {
              choose = [
                (setAlert "timer" { duration = "{{ repeat.item.seconds }}"; })
                (setAlert "alarm" { at = "{{ repeat.item.at }}"; })
                (setAlert "reminder" { at = "{{ repeat.item.at }}"; })
              ];
            }
          ];
        };
      }
    ];
  };

  hass.automations.wall_clock_mirror = {
    alias = "Wanduhr: Remembrance spiegeln";
    mode = "queued";
    trigger = [
      {
        trigger = "event";
        event_type = "remembrance_changed";
      }
      {
        trigger = "event";
        event_type = "remembrance_dismissed";
      }
      {
        trigger = "event";
        event_type = "remembrance_snoozed";
      }
      {
        trigger = "homeassistant";
        event = "start";
      }
    ];
    action = [ { action = config.hass.entities.script.wall_clock_mirror; } ];
  };
}
