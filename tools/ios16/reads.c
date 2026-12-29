// Put into a Debug build in the simulator (tools/ios16/reads.sh). Perception warns of each read of
// a model that no view follows, but not where it was. This writes the way there to stderr: a line
// of the app library's load address and the addresses in it, the innermost first.
#include <dlfcn.h>
#include <execinfo.h>
#include <os/log.h>
#include <stdio.h>
#include <string.h>

static os_log_t made(const char *subsystem, const char *category) {
  if (subsystem && category && !strcmp(subsystem, "com.apple.runtime-issues") && !strcmp(category, "PerceptionCore")) {
    void *frames[128];
    int count = backtrace(frames, 128);
    char line[4096];
    int size = 0;
    for (int index = 0; index < count && size < (int)sizeof(line) - 64; index++) {
      Dl_info image;
      if (!dladdr(frames[index], &image) || !strstr(image.dli_fname, READS_IN)) continue;
      if (!size) size = snprintf(line, sizeof(line), "read %p", image.dli_fbase);
      // A return address is past its call, whose line is meant.
      size += snprintf(line + size, sizeof(line) - size, " %p", (char *)frames[index] - 1);
    }
    if (size) fprintf(stderr, "%s\n", line);
  }
  return os_log_create(subsystem, category);
}

// Every other library's calls of the second go to the first.
__attribute__((used, section("__DATA,__interpose"))) static const struct {
  const void *new, *old;
} swap = {(const void *)made, (const void *)os_log_create};

// The simulator may start the app without a library it could not load, and say nothing.
__attribute__((constructor)) static void loaded(void) { fprintf(stderr, "reads: loaded\n"); }
