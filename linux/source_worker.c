// One QuickJS runtime per process. In particular, do not link this executable
// to GTK, Flutter or libmpv: MuJS and QuickJS export incompatible js_malloc.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

// The Linux flutter_js bridge ships as a shared object without headers. Use
// its opaque value ABI (flutter_js/quickjs/ffi.dart), and a plain runtime
// without Dart callbacks, module loaders or QuickJS libc extensions.
typedef struct JSRuntime JSRuntime;
typedef struct JSContext JSContext;
typedef struct JSValue JSValue;
extern JSRuntime* JS_NewRuntime(void);
extern void JS_SetMemoryLimit(JSRuntime*, size_t);
extern void JS_SetMaxStackSize(JSRuntime*, size_t);
extern JSContext* JS_NewContext(JSRuntime*);
extern int JS_ExecutePendingJob(JSRuntime*, JSContext**);
extern void JS_FreeContext(JSContext*);
extern void JS_FreeRuntime(JSRuntime*);
extern JSValue* jsEval(JSContext*, const char*, size_t, const char*, int);
extern JSValue* jsUNDEFINED(void);
extern JSValue* jsNewString(JSContext*, const char*);
extern JSValue* jsCall(JSContext*, JSValue*, JSValue*, int, JSValue*);
extern int jsIsException(JSValue*);
extern const char* jsToCString(JSContext*, JSValue*);
extern void jsFreeCString(JSContext*, const char*);
extern void jsFreeValue(JSContext*, JSValue*, int32_t);

// Input is a NUL-terminated bootstrap followed by JSON replies. Only the
// bootstrap is code; HTTP responses are always passed as string arguments.
static int run(JSRuntime* runtime, JSContext* context) {
  char* input = NULL;
  size_t capacity = 0;
  ssize_t size = getdelim(&input, &capacity, '\0', stdin);
  if (size <= 1 || input[size - 1] != '\0') {
    free(input);
    return 1;
  }
  JSValue* step = jsEval(context, input, size - 1, "source.js", 0);
  JSValue* receiver = jsUNDEFINED();
  int status = 1;
  if (!step || jsIsException(step) || !receiver) goto done;

  for (;;) {
    JSContext* pending_context = NULL;
    int jobs;
    do {
      jobs = JS_ExecutePendingJob(runtime, &pending_context);
    } while (jobs > 0);
    if (jobs < 0) break;

    JSValue* value = jsCall(context, step, receiver, 0, NULL);
    if (!value) break;
    const char* message =
        jsIsException(value) ? NULL : jsToCString(context, value);
    jsFreeValue(context, value, 1);
    if (!message) break;
    // Exactly one JSON line: '?' asks the parent for HTTP, '=' finishes.
    const int request = message[0] == '?';
    const size_t limit = request ? 1024 * 1024 : 4 * 1024 * 1024;
    const int sent = (request || message[0] == '=') &&
                     strlen(message) <= limit && !strpbrk(message, "\r\n") &&
                     puts(message) >= 0 && fflush(stdout) == 0;
    jsFreeCString(context, message);
    if (!sent) break;
    if (!request) {
      status = 0;
      break;
    }

    size = getdelim(&input, &capacity, '\0', stdin);
    if (size <= 1 || input[size - 1] != '\0') break;
    JSValue* reply = jsNewString(context, input);
    if (!reply) break;
    JSValue* result =
        jsIsException(reply) ? NULL : jsCall(context, step, receiver, 1, reply);
    jsFreeValue(context, reply, 1);
    if (!result) break;
    const int failed = jsIsException(result);
    jsFreeValue(context, result, 1);
    if (failed) break;
  }

done:
  if (receiver) jsFreeValue(context, receiver, 1);
  if (step) jsFreeValue(context, step, 1);
  free(input);
  return status;
}

int main(int argc, char** argv) {
  if (argc != 3) return 1;
  const unsigned long memory = strtoul(argv[1], NULL, 10);
  const unsigned long seconds = strtoul(argv[2], NULL, 10);
  if (memory < 1024 * 1024 || memory > 64 * 1024 * 1024 || !seconds) return 1;
  // The parent enforces the precise deadline. Also stop runaway JS if the
  // parent itself exits while this process is executing a synchronous loop.
  alarm(seconds);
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
