{
  config,
  lib,
  yaml,
  respeaker,
  ...
}:
let
  inherit (yaml)
    secret
    lambda
    include
    extend
    ordered
    remove
    ;

  run = code: { lambda = lambda code; };
  pkg = file: include "${respeaker}/packages/${file}";
  log = format: {
    "logger.log" = {
      level = "INFO";
      inherit format;
    };
  };
  phase = id: run "id(voice_assistant_phase) = \${voice_assist_${id}_phase_id};";
  setPhase = id: [
    (phase id)
    { "script.execute" = "control_leds"; }
  ];
  sound = id: "${respeaker}/sounds/${id}.opus";

  ledPhaseScripts = lib.concatLists (
    lib.mapAttrsToList
      (
        phase: id:
        let
          led = config.leds.${phase};
          channel =
            i: name:
            if led.color == null then
              lambda "return id(user_led_ring_color_${name});"
            else
              1.0 * builtins.elemAt led.color i;
        in
        [
          { id = remove id; }
          {
            inherit id;
            "then" =
              lib.optional (phase == "waiting") {
                lambda = lambda "id(animated_beam_position) = id(beam_direction).state;";
              }
              ++ [
                {
                  "script.execute" = {
                    id = "led_set_effect";
                    inherit (led) effect;
                    r = channel 0 "r";
                    g = channel 1 "g";
                    b = channel 2 "b";
                    inherit (led) speed brightness;
                  };
                }
              ];
          }
        ]
      )
      {
        waiting = "control_leds_voice_assistant_waiting_for_command_phase";
        listening = "control_leds_voice_assistant_listening_for_command_phase";
        thinking = "control_leds_voice_assistant_thinking_phase";
        replying = "control_leds_voice_assistant_replying_phase";
      }
  );

  packages = ordered [
    {
      name = "core_base";
      value = pkg "core/base.yaml";
    }
    {
      name = "core_media_player";
      value = pkg "core/media-player.yaml";
    }
    {
      name = "respeaker_xvf3800_hardware";
      value = pkg "xvf3800/hardware.yaml";
    }
    {
      name = "respeaker_xvf3800_voice_assistant";
      value = pkg "xvf3800/voice-assistant.yaml";
    }
    {
      name = "respeaker_xvf3800_leds";
      value = pkg "xvf3800/leds.yaml";
    }
    {
      name = "stubs";
      value = stubs;
    }
  ];

  stubs = {
    switch = [
      {
        platform = "template";
        id = "timer_ringing";
        name = "Timer ringing";
        internal = true;
        optimistic = true;
        restore_mode = "ALWAYS_OFF";
      }
      {
        platform = "template";
        id = "mute_sound";
        name = "Mute-unmute sound";
        icon = "mdi:bullhorn";
        entity_category = "config";
        optimistic = true;
        restore_mode = "RESTORE_DEFAULT_ON";
      }
    ];
    globals = [
      {
        id = "first_active_timer";
        type = "voice_assistant::Timer";
        restore_value = false;
      }
      {
        id = "is_timer_active";
        type = "bool";
        restore_value = false;
        initial_value = "false";
      }
    ];
    audio_file = [
      {
        id = "mute_switch_on_sound";
        file = sound "mute_switch_on";
      }
      {
        id = "mute_switch_off_sound";
        file = sound "mute_switch_off";
      }
      {
        id = "factory_reset_initiated_sound";
        file = sound "factory_reset_initiated";
      }
      {
        id = "factory_reset_cancelled_sound";
        file = sound "factory_reset_cancelled";
      }
      {
        id = "factory_reset_confirmed_sound";
        file = sound "factory_reset_confirmed";
      }
    ];
    script = [
      {
        id = "fetch_first_active_timer";
        "then" = [ ];
      }
      {
        id = "check_if_timers_active";
        "then" = [ ];
      }
      {
        id = "play_sound";
        parameters = {
          priority = "bool";
          sound_file = "string";
        };
        "then" = [
          {
            "if" = {
              condition = run "return priority;";
              "then" = [
                {
                  "media_player.stop" = {
                    id = "external_media_player";
                    announcement = true;
                  };
                }
              ];
            };
          }
          (run ''
            if ((id(external_media_player).state != media_player::MediaPlayerState::MEDIA_PLAYER_STATE_ANNOUNCING) || priority) {
              id(external_media_player)
                ->make_call()
                .set_media_url("audio-file://" + sound_file)
                .set_announcement(true)
                .perform();
            }'')
        ];
      }
    ];
  };

  wakeWordModels = lib.mapAttrsToList (id: word: {
    inherit id;
    model = toString word.manifest;
    probability_cutoff = word.probabilityCutoff;
  }) config.wakeWords;

  announceWakeWord = {
    "homeassistant.event" = {
      event = "esphome.wake_word_detected";
      data = {
        wake_word = lambda "return wake_word;";
        satellite = config.name;
      };
    };
  };

  onWakeWord = [
    {
      "if" = {
        condition."switch.is_off" = "mic_mute_switch";
        "then" = [
          {
            "if" = {
              condition."voice_assistant.is_running" = { };
              "then" =
                if config.restartOnWakeWord then
                  [
                    (log "Wake word during a run: restarting it")
                    (run "id(restart_pending) = true;")
                    announceWakeWord
                    { "voice_assistant.stop" = { }; }
                    {
                      wait_until = {
                        condition.not."voice_assistant.is_running" = { };
                        timeout = "1s";
                      };
                    }
                    {
                      "if" = {
                        condition."voice_assistant.is_running" = { };
                        "then" = [ (run "id(restart_pending) = false;") ];
                      };
                    }
                    { "voice_assistant.start".wake_word = lambda "return wake_word;"; }
                    { "script.execute" = "wake_word_start_hook"; }
                  ]
                else
                  [ (log "Wake word ignored: a run is active") ];
              "else" = [
                announceWakeWord
                {
                  "if" = {
                    condition."media_player.is_announcing".id = "external_media_player";
                    "then" = [
                      (log "Wake word: stopping the announcement")
                      {
                        "media_player.stop" = {
                          announcement = true;
                          id = "external_media_player";
                        };
                      }
                    ];
                    "else" = [
                      {
                        "if" = {
                          condition."switch.is_on" = "wake_sound";
                          "then" = [
                            {
                              "script.execute" = {
                                id = "play_sound";
                                priority = true;
                                sound_file = "wake_word_triggered_sound";
                              };
                            }
                            { delay = "300ms"; }
                          ];
                        };
                      }
                    ];
                  };
                }
                { "voice_assistant.start".wake_word = lambda "return wake_word;"; }
                { "script.execute" = "wake_word_start_hook"; }
              ];
            };
          }
        ];
        "else" = [ (log "Wake word ignored: microphone is muted") ];
      };
    }
  ];

  onError = [
    {
      "if" = {
        condition.and = [
          (run "return !id(init_in_progress);")
          (run ''return code != "duplicate_wake_up_detected";'')
          (run ''return code != "stt-no-text-recognized";'')
        ];
        "then" = setPhase "error";
      };
    }
  ];

  preRollMs = builtins.floor (config.sttPreRoll * 1000 + 0.5);

  voiceAssistant = {
    id = "va";
    microphone = {
      microphone = "i2s_mics";
      channels = 0;
    };
    media_player = "external_media_player";
    micro_wake_word = "mww";
    use_wake_word = false;
    noise_suppression_level = 0;
    auto_gain = "0 dbfs";
    volume_multiplier = 1;
    max_active_wake_words = config.maxActiveWakeWords;
    on_client_connected = [
      {
        "if" = {
          condition = [
            (run "return id(init_in_progress);")
            { "switch.is_on" = "mic_mute_switch"; }
          ];
          "then" = [ { "switch.turn_off" = "mic_mute_switch"; } ];
        };
      }
      (run "id(init_in_progress) = false;")
      { "micro_wake_word.start" = { }; }
    ]
    ++ setPhase "idle";
    on_client_disconnected = [
      { "voice_assistant.stop" = { }; }
    ]
    ++ setPhase "not_ready";
    on_error = onError;
    on_start = [
      (run "id(restart_pending) = false;")
      {
        "mixer_speaker.apply_ducking" = {
          id = "media_mixing_input";
          decibel_reduction = 20;
          duration = "0s";
        };
      }
    ];
    on_listening = setPhase "waiting_for_command";
    on_stt_vad_start = setPhase "listening_for_command";
    on_stt_vad_end = setPhase "thinking";
    on_intent_progress = [
      {
        "if" = {
          condition = run "return !x.empty();";
          "then" = setPhase "replying";
        };
      }
    ];
    on_tts_start = [
      {
        "if" = {
          condition = run "return id(voice_assistant_phase) != \${voice_assist_replying_phase_id};";
          "then" = setPhase "replying";
        };
      }
    ];
    on_end = [
      {
        wait_until.not."voice_assistant.is_running" = { };
      }
      {
        "if" = {
          condition = run "return !id(restart_pending);";
          "then" = [
            {
              "mixer_speaker.apply_ducking" = {
                id = "media_mixing_input";
                decibel_reduction = 0;
                duration = "1s";
              };
            }
            {
              "if" = {
                condition = run "return id(voice_assistant_phase) == \${voice_assist_error_phase_id};";
                "then" = [ { delay = "1s"; } ];
              };
            }
          ]
          ++ setPhase "idle";
        };
      }
    ];
  };
in
{
  config = {
    assertions = [
      {
        assertion = config.speaker != "local";
        message = "speaker = local is not implemented";
      }
    ];

    esphomeConfig = lib.recursiveUpdate {
      inherit packages;

      esphome = {
        inherit (config) name;
        friendly_name = config.name;
        min_version = "2026.12.0";
        project.name = "charludo.satellite-firmware";
      };

      esp32 = {
        board = "esp32-s3-devkitc-1";
        cpu_frequency = "240MHz";
        variant = "esp32s3";
        flash_size = "8MB";
        framework = {
          type = "esp-idf";
          version = "recommended";
          sdkconfig_options = {
            CONFIG_ESP32S3_DATA_CACHE_64KB = "y";
            CONFIG_ESP32S3_DATA_CACHE_LINE_64B = "y";
            CONFIG_ESP32S3_INSTRUCTION_CACHE_32KB = "y";
            CONFIG_SPIRAM_RODATA = "y";
            CONFIG_SPIRAM_FETCH_INSTRUCTIONS = "y";
            CONFIG_BT_ALLOCATION_FROM_SPIRAM_FIRST = "y";
            CONFIG_BT_BLE_DYNAMIC_ENV_MEMORY = "y";
            CONFIG_MBEDTLS_EXTERNAL_MEM_ALLOC = "y";
            CONFIG_MBEDTLS_SSL_PROTO_TLS1_3 = "y";
          };
          advanced.flash_chip = "gd";
        };
      };

      wifi = {
        ssid = secret "wifi_ssid";
        password = secret "wifi_password";
        fast_connect = config.wifi.hiddenSsid;
        power_save_mode = "none";
        reboot_timeout = "10min";
      }
      // lib.optionalAttrs (config.wifi.address != null) { use_address = config.wifi.address; };

      api.encryption.key = secret "api_key";

      ota = [
        {
          platform = "esphome";
          encryption = { };
        }
      ];

      logger = {
        level = config.logLevel;
        initial_level = config.logLevel;
        logs = {
          sensor = "WARN";
          voice_assistant = "INFO";
          micro_wake_word = "INFO";
          i2s_audio = "WARN";
          respeaker_xvf3800 = "INFO";
        };
      };

      i2c = [
        {
          id = "internal_i2c";
          sda = "GPIO5";
          scl = "GPIO6";
          scan = true;
          frequency = "400kHz";
        }
      ];

      psram = {
        mode = "octal";
        speed = "80MHz";
        ignore_not_found = false;
      };

      external_components = [
        {
          source = {
            type = "local";
            path = "${respeaker}/esphome/components";
          };
          components = [
            "respeaker_xvf3800"
            "aic3104"
            "decimator"
          ];
        }
      ];

      respeaker_xvf3800.firmware.url = "https://github.com/formatBCE/Respeaker-ESPHome-integration/raw/${respeaker.tag}/respeaker_xvf3800_i2s_master_v1.1.0_48k.bin";

      micro_wake_word = {
        id = "mww";
        microphone = {
          microphone = "i2s_mics";
          channels = 1;
          gain_factor = 1;
        };
        stop_after_detection = false;
        models = wakeWordModels;
        on_wake_word_detected = onWakeWord;
      };

      audio_file = [
        {
          id = "wake_word_triggered_sound";
          file = sound "wake_word_triggered";
        }
      ];

      globals = [
        {
          id = "restart_pending";
          type = "bool";
          restore_value = false;
          initial_value = "false";
        }
      ];

      switch = [
        {
          platform = "template";
          id = "wake_sound";
          name = "Wake sound";
          icon = "mdi:bullhorn";
          entity_category = "config";
          optimistic = true;
          restore_mode = if config.wakeSound then "RESTORE_DEFAULT_ON" else "RESTORE_DEFAULT_OFF";
        }
      ];

      select = [
        {
          id = extend "dsp_route";
          initial_option =
            if config.dspRoute == "asr" then "ASR to STT and wake word" else "Comms to STT, ASR to wake word";
        }
      ];

      voice_assistant =
        voiceAssistant // lib.optionalAttrs (preRollMs > 0) { stt_pre_roll = "${toString preRollMs}ms"; };

      media_player = [
        {
          id = extend "external_media_player";
          announcement_pipeline.format = config.announcementFormat;
        }
      ];

      interval = [
        {
          interval = "10s";
          "then" = [
            {
              "if" = {
                condition.and = [
                  { "voice_assistant.connected" = { }; }
                  (run "return !id(init_in_progress);")
                  { not."micro_wake_word.is_running" = { }; }
                ];
                "then" = [
                  {
                    "logger.log" = {
                      level = "WARN";
                      format = "Wake word detection stopped, restarting it";
                    };
                  }
                  { "micro_wake_word.start" = { }; }
                ];
              };
            }
          ];
        }
      ];

      script = [
        {
          id = "wake_word_start_hook";
          "then" = [ ];
        }
      ]
      ++ ledPhaseScripts;
    } config.extraConfig;
  };
}
