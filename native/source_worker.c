// One QuickJS runtime per process. In particular, do not link this executable
// to GTK, Flutter or libmpv: MuJS and QuickJS export incompatible js_malloc.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#ifdef _WIN32
#include <fcntl.h>
#include <io.h>
#include <windows.h>
#else
#include <unistd.h>
#endif

#include "quickjs.h"

#ifdef _WIN32
static VOID CALLBACK expire(PVOID unused, BOOLEAN fired) {
  TerminateProcess(GetCurrentProcess(), 1);
}
#endif

// A four-byte little-endian length followed by UTF-8. Allow for escaping a
// 2 MiB HTTP response as JSON. JS_Eval also needs a trailing NUL.
static char* read_frame(size_t* size) {
  uint8_t header[4];
  if (fread(header, 1, sizeof(header), stdin) != sizeof(header)) return NULL;
  *size = header[0] | ((size_t)header[1] << 8) | ((size_t)header[2] << 16) |
          ((size_t)header[3] << 24);
  if (!*size || *size > 16 * 1024 * 1024) return NULL;
  char* input = malloc(*size + 1);
  if (!input || fread(input, 1, *size, stdin) != *size) {
    free(input);
    return NULL;
  }
  input[*size] = '\0';
  return input;
}

static int run(JSRuntime* runtime, JSContext* context) {
  size_t size;
  char* input = read_frame(&size);
  if (!input) return 1;
  JSValue step = JS_Eval(context, input, size, "source.js", JS_EVAL_TYPE_GLOBAL);
  free(input);
  if (JS_IsException(step)) return 1;

  int status = 1;
  for (;;) {
    JSContext* pending_context = NULL;
    int jobs;
    do {
      jobs = JS_ExecutePendingJob(runtime, &pending_context);
    } while (jobs > 0);
    if (jobs < 0) break;

    JSValue value = JS_Call(context, step, JS_UNDEFINED, 0, NULL);
    if (JS_IsException(value)) break;
    const char* message = JS_ToCStringLen(context, &size, value);
    JS_FreeValue(context, value);
    if (!message) break;
    // Exactly one JSON line: '?' asks the parent for HTTP, '=' finishes.
    const int request = message[0] == '?';
    const size_t limit = request ? 1024 * 1024 : 4 * 1024 * 1024;
    const int sent = (request || message[0] == '=') && size <= limit &&
                     strlen(message) == size && !strpbrk(message, "\r\n") &&
                     puts(message) >= 0 && fflush(stdout) == 0;
    JS_FreeCString(context, message);
    if (!sent) break;
    if (!request) {
      status = 0;
      break;
    }

    // Only the first frame is code. Pass replies as string arguments.
    input = read_frame(&size);
    if (!input) break;
    JSValue reply = JS_NewStringLen(context, input, size);
    free(input);
    if (JS_IsException(reply)) break;
    JSValue result = JS_Call(context, step, JS_UNDEFINED, 1, &reply);
    JS_FreeValue(context, reply);
    if (JS_IsException(result)) break;
    JS_FreeValue(context, result);
  }
  JS_FreeValue(context, step);
  return status;
}

int main(int argc, char** argv) {
  if (argc != 3) return 1;
  const unsigned long memory = strtoul(argv[1], NULL, 10);
  const unsigned long seconds = strtoul(argv[2], NULL, 10);
  if (memory < 1024 * 1024 || memory > 64 * 1024 * 1024 ||
      !seconds || seconds > UINT32_MAX / 1000) return 1;
  // The parent enforces the precise deadline. Also stop runaway JS if the
  // parent itself exits while this process is executing a synchronous loop.
#ifdef _WIN32
  HANDLE timer;
  if (_setmode(_fileno(stdin), _O_BINARY) < 0 ||
      _setmode(_fileno(stdout), _O_BINARY) < 0 ||
      !CreateTimerQueueTimer(&timer, NULL, expire, NULL, seconds * 1000, 0,
                             WT_EXECUTEONLYONCE)) return 1;
#else
  alarm(seconds);
#endif
  JSRuntime* runtime = JS_NewRuntime();
  if (!runtime) return 1;
  JS_SetMemoryLimit(runtime, memory);
  JS_SetMaxStackSize(runtime, 1024 * 1024);
  JSContext* context = JS_NewContext(runtime);
  const int status = context ? run(runtime, context) : 1;
  if (context) JS_FreeContext(context);
  JS_FreeRuntime(runtime);
  return status;
}
