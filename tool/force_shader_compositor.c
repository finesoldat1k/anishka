// Test-only libepoxy override. Select Flutter's NVIDIA/no-blit compositor path
// while Mesa still executes the GL calls. Never shipped inside the AppImage.
// Regression: https://github.com/flutter/flutter/issues/195885
#include <epoxy/egl.h>
#include <epoxy/gl.h>
#include <stdio.h>

static const GLubyte* GLAPIENTRY shader_vendor(GLenum name) {
  if (name == GL_VENDOR) {
    static int reported = 0;
    if (__sync_bool_compare_and_swap(&reported, 0, 1)) {
      fputs("anishka-test: forcing NVIDIA shader compositor\n", stderr);
    }
    return (const GLubyte*)"NVIDIA (anishka compositor regression test)";
  }
  PFNGLGETSTRINGPROC real_get_string =
      (PFNGLGETSTRINGPROC)eglGetProcAddress("glGetString");
  return real_get_string(name);
}

PFNGLGETSTRINGPROC epoxy_glGetString = shader_vendor;
