// Reads a film (`simctl io recordVideo`) frame by frame, for the checks in this folder.
// Objective-C on purpose: Swift's first `import AVFoundation` took 228 s on a busy runner, of
// which 25 s were work (#1553). A Swift check can use this header as its bridging header.
#include <stddef.h>
#include <stdint.h>

/// One frame: 32-bit BGRA pixels, `row` bytes for each line. Valid only inside the callback.
typedef struct {
  int number;  // from 0
  double seconds;
  const uint8_t *pixels;
  size_t row, width, height;
} FilmFrame;

/// Calls `each` for every frame, until it returns 0. Returns the number of frames it gave, or -1
/// with the reason on stderr when the film cannot be read to its end.
int film_read(const char *path, int (^each)(const FilmFrame *frame));

/// Saves a frame as a PNG at full size. Returns 0 when it fails.
int film_save(const FilmFrame *frame, const char *path);
