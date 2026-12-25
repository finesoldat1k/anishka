#include <stddef.h>
#include <stdlib.h>

// MuJS (loaded by libmpv) exports these names with an incompatible ABI. Any
// call here means QuickJS resolved an internal allocation through another DSO.
void *js_malloc(void *context, size_t size) {
  abort();
}

void *js_realloc(void *context, void *pointer, size_t size) {
  abort();
}

void js_free(void *context, void *pointer) {
  abort();
}
