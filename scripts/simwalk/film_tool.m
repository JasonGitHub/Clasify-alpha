// The film tool of darkstart.sh.
// film_tool frames <film.mov>: writes each frame small, as raw RGB, to stdout for darkstart.py: a
//   line "F <seconds> <width> <height>", then width * height * 3 bytes. One pixel of 16 x 16 is kept.
// film_tool save <film.mov> <folder>: saves single frames as PNG at full size, with a line
//   "<frame number> <name>" for each on stdin (darkstart.py writes them). Frames count from 0.
#import "film_reader.h"
#import <Foundation/Foundation.h>

static int frames(const char *film) {
  const size_t step = 16;
  int count = film_read(film, ^(const FilmFrame *f) {
    size_t columns = 0, lines = 0;
    for (size_t x = step / 2; x < f->width; x += step) columns++;
    for (size_t y = step / 2; y < f->height; y += step) lines++;
    printf("F %f %zu %zu\n", f->seconds, columns, lines);
    for (size_t y = step / 2; y < f->height; y += step) {
      for (size_t x = step / 2; x < f->width; x += step) {
        const uint8_t *p = f->pixels + y * f->row + x * 4;
        const uint8_t rgb[3] = {p[2], p[1], p[0]};
        fwrite(rgb, 1, sizeof rgb, stdout);
      }
    }
    return 1;
  });
  return count < 0 || fflush(stdout) != 0 ? 1 : 0;
}

static int save(const char *film, NSString *folder) {
  NSMutableDictionary<NSNumber *, NSString *> *names = [NSMutableDictionary dictionary];
  int number;
  char name[64];
  while (scanf("%d %63s", &number, name) == 2) names[@(number)] = @(name);
  if (names.count == 0) return 0;
  __block int failed = 0;
  int count = film_read(film, ^(const FilmFrame *f) {
    NSString *name = names[@(f->number)];
    if (name) {
      NSString *path = [folder stringByAppendingPathComponent:[name stringByAppendingPathExtension:@"png"]];
      if (!film_save(f, path.fileSystemRepresentation)) failed = 1;
      [names removeObjectForKey:@(f->number)];
    }
    return names.count > 0 ? 1 : 0;
  });
  if (names.count > 0) fprintf(stderr, "film: the film has %d frames only\n", count);
  return failed || names.count > 0 ? 1 : 0;
}

int main(int argc, const char *argv[]) {
  @autoreleasepool {
    if (argc == 3 && strcmp(argv[1], "frames") == 0) return frames(argv[2]);
    if (argc == 4 && strcmp(argv[1], "save") == 0) return save(argv[2], @(argv[3]));
    fprintf(stderr, "usage: film_tool frames <film.mov> | film_tool save <film.mov> <folder>\n");
    return 2;
  }
}
