{ python3Packages, writers }:
# Needs a PulseAudio server (PULSE_SERVER); the satellite's pipewire-pulse provides it.
writers.writePython3Bin "room-recorder" {
  libraries = with python3Packages; [
    soundcard
    soundfile
  ];
  flakeIgnore = [ "E501" ];
} (builtins.readFile ./room_recorder.py)
