{ config, lib, ... }:
let
  e = config.hass.entities;
  player = e.media_player.alle;

  playMA = mediaType: mediaId: {
    action = "music_assistant.play_media";
    target.entity_id = player;
    data = {
      media_id = mediaId;
      media_type = mediaType;
    };
  };
  playPlaylist = name: [ (playMA "playlist" name) ];

  silent = lib.ha.voice.silentAction;
  ack = lib.ha.voice.acknowledgeAction;
  unmute = lib.ha.voice.unmuteSatellite { inherit config; };

  # Unlike MusikSpielen, says what it queued: queuing is otherwise silent.
  enqueue = mode: queued: sentences: {
    inherit sentences;
    lists.musik.wildcard = true;
    continuations = queueFollowUps;
    script = {
      action = [
        {
          action = "mallard.play";
          target.entity_id = player;
          data = {
            query = "{{ musik }}";
            enqueue = mode;
          };
          response_variable = "r";
        }
        {
          stop = "";
          response_variable = "r";
        }
      ];
      speech.text = ''
        {%- set r = action_response -%}
        {%- if not r.found -%}Dazu habe ich nichts gefunden.
        {%- elif not r.played -%}{{ r.name }} kann ich nicht abspielen.
        {%- else -%}{{ r.name }} ${queued}.
        {%- endif -%}
      '';
    };
  };

  # What the player plays, said by mallard: `rules` names one of its rule
  # sets ("what", "who"), `options` its options (each on, off or left to
  # the rule set's default; the rest come from integration-mallard.nix).
  # Everything mallard can say about a track, for "genau".
  everything = {
    key = true;
    catalog = true;
    composed = true;
    year = true;
    place = true;
    composers = true;
    lyricists = true;
    librettists = true;
    arrangers = true;
    conductor = true;
    ensembles = true;
    soloists = true;
    singers = true;
    members = true;
    featured = true;
    otherPerformers = true;
    roles = true;
    versions = true;
    album = true;
  };
  # "who" has no `set` option; "what" does.
  everythingWhat = everything // {
    set = true;
  };

  describe = rules: options: sentences: {
    inherit sentences;
    continuations = describeFollowUps;
    script = {
      action = [
        {
          action = "mallard.describe";
          target.entity_id = player;
          data = { inherit rules options; };
          response_variable = "r";
        }
        {
          stop = "";
          response_variable = "r";
        }
      ];
      # An empty sentence: nothing asked is known about this track.
      speech.text = "{{ action_response[${builtins.toJSON player}].sentence or 'Das weiß ich nicht.' }}";
    };
  };

  # "Und danach …" always queues at the end: "next" would put each one before the last.
  queueFollowUps = [
    {
      sentences = [
        "(als Nächstes|danach|dann) [noch] {musik}"
        "(als Nächstes|danach|dann) (spiele|spiel) {musik}"
        "(spiele|spiel) (als Nächstes|danach|dann) {musik}"
      ];
      command = "Füge {musik} zur Warteschlange hinzu";
    }
  ];

  describeFollowUps = [
    {
      sentences = [
        "was [ist|läuft] das"
        "was ist das für ein (Lied|Song|Titel|Stück)"
      ];
      command = "Was ist das";
    }
    {
      sentences = [ "von wem [ist das]" ];
      command = "Von wem ist das";
    }
    {
      sentences = [ "wer (spielt|singt|ist) [das|da]" ];
      command = "Wer spielt das";
    }
    {
      sentences = [
        "[was] genau"
        "was (ist|läuft) das genau"
      ];
      command = "Was ist das genau";
    }
    {
      sentences = [
        "wer genau"
        "wer (spielt|singt) [da|das] genau"
      ];
      command = "Wer spielt da genau";
    }
  ];
in
{
  hass.voice.intents = {
    MusikAn = silent (unmute {
      sentences = [
        "(Spiele|Spiel|Starte) [etwas|ein bisschen|irgendwelche|zufällige] Musik"
        "Musik [an|abspielen|starten]"
      ];
      script = {
        action = playPlaylist "500 random tracks (from library)";
        speech.text = "Spiele 500 zufällige Titel.";
      };
    });

    MusikFortsetzen = silent (unmute {
      sentences = [
        "Musik (fortsetzen|weiter)"
        "(Mache|Setze) Musik fort"
        "(Fortsetzen|Weiter abspielen|Weiterspielen|Spiel weiter)"
        "Wiedergabe (fortsetzen|weiter)"
        "Setze [die] Wiedergabe fort"
      ];
      script = {
        action = [
          {
            action = "media_player.media_play";
            target.entity_id = player;
          }
        ];
        speech.text = "Wird fortgesetzt.";
      };
    });

    MusikPause = silent (unmute {
      sentences = [
        "(Pausiere|Stoppe) die Musik"
        "Musik (pausieren|anhalten|stoppen|aus)"
        "Pause"
      ];
      script = {
        action = [
          {
            action = "media_player.media_pause";
            target.entity_id = player;
          }
        ];
        speech.text = "Pausiert.";
      };
    });

    MusikNaechster = silent (unmute {
      sentences = [
        "(Nächster|Nächstes) (Titel|Song|Lied)"
        "Skip"
        "Weiter"
      ];
      script = {
        action = [
          {
            action = "media_player.media_next_track";
            target.entity_id = player;
          }
        ];
        speech.text = "Nächster Titel.";
      };
    });

    MusikShuffleAn = ack (unmute {
      sentences = [
        "(Shuffle|Mischen|Zufallswiedergabe) [an|ein|aktivieren]"
      ];
      script = {
        action = [
          {
            action = "media_player.shuffle_set";
            target.entity_id = player;
            data.shuffle = true;
          }
        ];
        speech.text = "Shuffle aktiviert.";
      };
    });

    MusikShuffleAus = ack (unmute {
      sentences = [
        "(Shuffle|Mischen|Zufallswiedergabe) (aus|deaktivieren)"
      ];
      script = {
        action = [
          {
            action = "media_player.shuffle_set";
            target.entity_id = player;
            data.shuffle = false;
          }
        ];
        speech.text = "Shuffle deaktiviert.";
      };
    });

    MusikLoopAn = ack (unmute {
      sentences = [
        "(Wiederholung|Wiederholen) [an|ein|aktivieren]"
      ];
      script = {
        action = [
          {
            action = "media_player.repeat_set";
            target.entity_id = player;
            data.repeat = "all";
          }
        ];
        speech.text = "Wiederholen aktiviert.";
      };
    });

    MusikLoopAus = ack (unmute {
      sentences = [
        "(Wiederholung|Wiederholen) (aus|deaktivieren)"
      ];
      script = {
        action = [
          {
            action = "media_player.repeat_set";
            target.entity_id = player;
            data.repeat = "off";
          }
        ];
        speech.text = "Wiederholen deaktiviert.";
      };
    });

    MusikPlayerNeustart = unmute {
      sentences = [
        "(Player|Spieler|Sonos) (neu starten|neustarten|resetten)"
      ];
      script = {
        action = [ { action = e.script.sonos_reset; } ];
        speech.text = "Player wird neu gestartet.";
      };
    };

    MusikZufaelligesAlbum = silent (unmute {
      sentences = [
        "[Spiele|Spiel] [ein] (zufälliges Album|Zufallsalbum)"
      ];
      script = {
        action = playPlaylist "Random Album (from library)";
        speech.text = "Spiele ein zufälliges Album.";
      };
    });

    MusikZufaelligerKuenstler = silent (unmute {
      sentences = [
        "(Spiele|Spiel) [einen] (zufälligen|zufälliger) (Künstler|Artist)"
      ];
      script = {
        action = playPlaylist "Random Artist (from library)";
        speech.text = "Spiele einen zufälligen Künstler.";
      };
    });

    MusikNeueMusik = silent (unmute {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Spiele die neue[sten|n] (Musik|Tracks|Titel|Lieder)"
        "Spiele neue[sten|n] (Musik|Tracks|Titel|Lieder)"
        "Spiel die neue[sten|n] (Musik|Tracks|Titel|Lieder)"
        "Spiel neue[sten|n] (Musik|Tracks|Titel|Lieder)"
        "(Spiele|Spiel) kürzlich hinzugefügte (Musik|Tracks|Titel|Lieder)"
      ];
      script = {
        action = playPlaylist "Recently added tracks";
        speech.text = "Spiele kürzlich hinzugefügte Musik.";
      };
    });

    MusikKuerzlichGespielt = silent (unmute {
      sentences = [
        # Split: closest_intent expands a pattern into at most 16 forms.
        "Spiele [die ]zuletzt (gehörten|gespielten) (Titel|Lieder|Tracks)"
        "Spiel [die ]zuletzt (gehörten|gespielten) (Titel|Lieder|Tracks)"
        "Spiel (die|den) selben Song[s] nochmal"
      ];
      script = {
        action = playPlaylist "Recently played tracks";
        speech.text = "Spiele zuletzt gehörte Titel.";
      };
    });

    # Everything else said after "Spiele …" goes to mallard as one request:
    # tracks, albums, artists, works, genres, playlists, themes. Silent when
    # music starts; only a miss is said.
    MusikSpielen = unmute {
      sentences = [
        "(Spiele|Spiel|Starte) {musik}"
        "Musik von {musik}"
      ];
      lists.musik.wildcard = true;
      continuations = queueFollowUps;
      script = {
        action = [
          {
            action = "mallard.play";
            target.entity_id = player;
            data = {
              query = "{{ musik }}";
              enqueue = "replace";
            };
            response_variable = "r";
          }
          {
            stop = "";
            response_variable = "r";
          }
        ];
        card = {
          type = "tts_relay";
          title = "{{ 'silent' if action_response.played else '' }}";
          content = "";
        };
        speech.text = ''
          {%- set r = action_response -%}
          {%- if not r.found -%}Dazu habe ich nichts gefunden.
          {%- elif not r.played -%}{{ r.name }} kann ich nicht abspielen.
          {%- else -%}Spiele {{ r.name }}
          {%- endif -%}
        '';
      };
    };

    MusikAlsNaechstes = unmute (
      enqueue "next" "kommt als Nächstes" [
        "(Spiele|Spiel) (als Nächstes|danach) {musik}"
        "(Danach|Als Nächstes) (spiele|spiel) {musik}"
      ]
    );

    MusikAnhaengen = unmute (
      enqueue "add" "ist in der Warteschlange" [
        "Füge {musik} zur Warteschlange hinzu"
        "(Hänge|Häng) {musik} an die Warteschlange an"
      ]
    );

    MusikWasIstDas = describe "what" { } [
      "Was ist das"
      "Was (läuft|spielt) [da|hier|gerade|jetzt]"
      # Split: closest_intent expands each pattern into at most 16 forms,
      # and as one pattern "Was für ein Titel ist das" was cut off.
      "Was [für ein|ein] (Lied|Song|Titel|Stück) ist das"
      # Split: closest_intent expands a pattern into at most 16 forms.
      "Was [für ein|ein] (Lied|Song|Titel|Stück) läuft"
      "Was für ein (Lied|Song|Titel|Stück) läuft (da|hier|gerade|jetzt)"
      "Was ein (Lied|Song|Titel|Stück) läuft (da|hier|gerade|jetzt)"
      "Was (Lied|Song|Titel|Stück) läuft (da|hier|gerade|jetzt)"
      # Split: closest_intent expands a pattern into at most 16 forms.
      "Welche[s] (Lied|Song|Titel|Stück|Album) ist das"
      "Welche(r|n) (Lied|Song|Titel|Stück|Album) ist das"
    ];

    MusikWerSpieltDas = describe "who" { } [
      "Wer (spielt|singt) [das|da|hier|gerade|jetzt]"
      "Wer ist das"
    ];

    # "Von wem": the people with the composer, „Edward Elgar, gespielt von …".
    MusikVonWemIstDas = describe "who" { composers = true; } [ "Von wem ist das" ];

    MusikWasGenau = describe "what" everythingWhat [
      "Was (ist|läuft|spielt) [da|das] genau"
      "Was ist das genau für ein (Lied|Song|Titel|Stück)"
    ];

    MusikWerGenau = describe "who" everything [
      "Wer (spielt|singt) [da|das] genau"
    ];
  };
}
