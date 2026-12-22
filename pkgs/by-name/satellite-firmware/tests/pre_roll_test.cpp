// Host-side test of the STT pre-roll layout helpers (patches/esphome/0002-stt-pre-roll.patch, pre_roll.h).
// Compiled with the patched tree's voice_assistant directory on the include path.
#include "pre_roll.h"

#include <cstdio>
#include <cstdlib>
#include <cstring>

using namespace esphome::voice_assistant;

static void check(bool ok, const char *what) {
  if (!ok) {
    std::fprintf(stderr, "FAILED: %s\n", what);
    std::exit(1);
  }
}

int main() {
  // 16 x int16 {1, -1, 2, -2}, little-endian, repeated to 128 bytes
  static const uint8_t expected[8] = {0x01, 0x00, 0xff, 0xff, 0x02, 0x00, 0xfe, 0xff};
  check(sizeof(MARKER) == 128 && MARKER_SIZE == 128, "marker is 128 bytes");
  for (size_t i = 0; i < MARKER_SIZE; i++) {
    check(MARKER[i] == expected[i % 8], "marker bytes");
  }

  // The marker split across two chunks of 100 bytes
  uint8_t chunk1[100];
  uint8_t chunk2[100];
  std::memset(chunk1, 0x55, sizeof(chunk1));
  std::memset(chunk2, 0x55, sizeof(chunk2));
  size_t marker_left = MARKER_SIZE;
  check(write_marker(chunk1, sizeof(chunk1), marker_left) == 100, "first chunk is all marker");
  check(marker_left == 28, "28 marker bytes left after the first chunk");
  check(std::memcmp(chunk1, MARKER, 100) == 0, "first chunk holds marker bytes 0..99");
  check(write_marker(chunk2, sizeof(chunk2), marker_left) == 28, "second chunk takes the rest");
  check(marker_left == 0, "marker done");
  check(std::memcmp(chunk2, MARKER + 100, 28) == 0, "second chunk starts with marker bytes 100..127");
  for (size_t i = 28; i < sizeof(chunk2); i++) {
    check(chunk2[i] == 0x55, "the rest of the second chunk is untouched");
  }
  check(write_marker(chunk2, sizeof(chunk2), marker_left) == 0 && chunk2[0] == MARKER[100],
        "nothing written once the marker is done");

  // 1000 ms before the detection plus 96 ms (three chunks) since it
  check(pre_roll_target_bytes(1000, 96) == 35072, "target bytes of 1000 ms + 96 ms");
  check(pre_roll_target_bytes(1000, 0) == 32000, "target bytes without audio since the detection");
  check(pre_roll_silence_bytes(1000) == 32000, "silence pre-roll of 1000 ms");
  check(pre_roll_silence_bytes(0) == 0, "no silence without pre-roll");

  std::puts("pre-roll ok");
  return 0;
}
