{ requireFile }:
# Parakeet Ultra fine-tuned on our own speech (Nov 28 2026): moondream's Parakeet Ultra with the top 4 encoder layers,
# decoder and joint trained on ~97 min of room speech and satellite commands, Marie's commands weighted 3x, epoch 5
# (run k4-lr3e-5-marie3-seed2; recipe and every number in voice-pipeline/stt/README.md, how to redo it in
# voice-pipeline/stt/TRAINING.md). The same ONNX graph as
# Masterx/parakeet-tdt-0.6b-ultra-onnx with new weights (stt/write_onnx.py), so the NPU server takes it as is.
#
# Held-out commands, ONNX on CPU as the server runs it: Marie 69 -> 91 of 125 right actions, Charlotte 246 -> 255 of
# 277; wrong actions Marie 31 % -> 19 % / 16 % -> 10 % (pick / test set).
#
# 2.4 GB of our own data, so not in git and not downloadable: add it to the store of every machine that builds
# SRV-VOICE (here and the CI runner) once, from the export directory with this exact name:
#   nix-store --add-fixed --recursive sha256 parakeet-ultra-marie-k4-seed2-onnx
requireFile {
  name = "parakeet-ultra-marie-k4-seed2-onnx";
  hashMode = "recursive";
  hash = "sha256-F7AyT5YFN5++BLIzCG3YPcNIJVc/k6e21THv8EeHb/E=";
  message = ''
    The fine-tuned Parakeet Ultra model is not downloadable. On hub it is exported to
    ~/Projekte/voice-pipeline/stt/models/nix-add/parakeet-ultra-marie-k4-seed2-onnx; add it with
      nix-store --add-fixed --recursive sha256 ~/Projekte/voice-pipeline/stt/models/nix-add/parakeet-ultra-marie-k4-seed2-onnx
  '';
}
