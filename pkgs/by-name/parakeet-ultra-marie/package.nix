{ requireFile }:
# Parakeet Ultra fine-tuned on our own speech (final round, Dec 2026): moondream's Parakeet Ultra with the top
# encoder layers, decoder and joint trained on all labelled room speech and satellite commands (3202 clips, no held-out
# set), Marie's commands weighted 3x, 8 epochs, augmented (RUN: fill in the picked run, e.g. final-augk6-s1). Recipe and
# results in voice-training-pipeline data/results/final-2026-12-18/stt-picks.md. The same ONNX graph as
# Masterx/parakeet-tdt-0.6b-ultra-onnx with new weights, so the NPU server takes it as is.
#
# 2.4 GB of our own data, so not in git and not downloadable: add it to the store of every machine that builds
# SRV-VOICE (here and the CI runner) once, from the export directory with this exact name:
#   nix-store --add-fixed --recursive sha256 parakeet-ultra-marie-final-onnx
requireFile {
  name = "parakeet-ultra-marie-final-onnx";
  hashMode = "recursive";
  # Placeholder until the picked model is exported: gpu/stt/export_final.sh prints the real hash.
  hash = "sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA=";
  message = ''
    The fine-tuned Parakeet Ultra model is not downloadable. On hub it is exported to
    ~/Projekte/voice-pipeline/stt/models/nix-add/parakeet-ultra-marie-final-onnx; add it with
      nix-store --add-fixed --recursive sha256 ~/Projekte/voice-pipeline/stt/models/nix-add/parakeet-ultra-marie-final-onnx
  '';
}
