// This file is a part of media_kit
// (https://github.com/media-kit/media-kit).
//
// Copyright © 2021 & onwards, Hitesh Kumar Saini <saini123hitesh@gmail.com>.
// All rights reserved.
// Use of this source code is governed by MIT license that can be found in the
// LICENSE file.

#include "include/media_kit_video/video_output.h"
#include "include/media_kit_video/texture_gl.h"
#include "include/media_kit_video/texture_sw.h"

#include <epoxy/egl.h>
#include <epoxy/glx.h>
#include <gdk/gdkwayland.h>
#include <gdk/gdkx.h>

struct _VideoOutput {
  GObject parent_instance;
  TextureGL* texture_gl;
  EGLDisplay egl_display; /* EGL display for mpv rendering (shared with flutter). */
  EGLContext egl_context; /* mpv context sharing textures with Flutter. */
  EGLSurface egl_surface; /* Place holder surface for activating egl context */
  guint8* pixel_buffer;
  TextureSW* texture_sw;
  GMutex mutex; /* Only used in S/W rendering. */
  mpv_handle* handle;
  mpv_render_context* render_context;
  gint width;  /* Updated from videoParams on the platform thread. */
  gint height;
  VideoOutputConfiguration configuration;
  TextureUpdateCallback texture_update_callback;
  gpointer texture_update_callback_context;
  FlTextureRegistrar* texture_registrar;
  gint destroyed;
  gint render_context_ready;
  gboolean owns_egl_context;
  guint texture_frame_source;
};

G_DEFINE_TYPE(VideoOutput, video_output, G_TYPE_OBJECT)

static void video_output_dispose(GObject* object) {
  VideoOutput* self = VIDEO_OUTPUT(object);
  g_atomic_int_set(&self->destroyed, TRUE);
  g_atomic_int_set(&self->render_context_ready, FALSE);

  if (self->texture_frame_source != 0) {
    g_source_remove(self->texture_frame_source);
    self->texture_frame_source = 0;
  }

  // H/W
  if (self->texture_gl) {
    // Unregistering queues work on the raster thread; a populate already in
    // flight can still be using mpv's context. Wait until it has restored
    // Flutter's context before binding or freeing any of these resources.
    texture_gl_lock(self->texture_gl);
    if (self->render_context != NULL) {
      mpv_render_context_set_update_callback(self->render_context, NULL, NULL);
    }
    EGLDisplay current_display = eglGetCurrentDisplay();
    EGLContext current_context = eglGetCurrentContext();
    EGLSurface current_draw = eglGetCurrentSurface(EGL_DRAW);
    EGLSurface current_read = eglGetCurrentSurface(EGL_READ);
    GdkGLContext* current_gdk_context = gdk_gl_context_get_current();
    if (current_gdk_context != NULL) {
      g_object_ref(current_gdk_context);
    }

    // GLX and EGL cannot both own the platform thread's desktop GL binding.
    // GTK's GLX context does not appear in eglGetCurrentContext(), and leaves
    // eglMakeCurrent failing with EGL_BAD_ACCESS unless it is unbound first.
    if (current_context == EGL_NO_CONTEXT && current_gdk_context != NULL) {
      gdk_gl_context_clear_current();
    }

    // Both mpv and the texture must be released with mpv's own context current.
    if (self->egl_context != EGL_NO_CONTEXT) {
      if (!eglMakeCurrent(self->egl_display, EGL_NO_SURFACE, EGL_NO_SURFACE,
                          self->egl_context)) {
        g_warning("media_kit: VideoOutput: Failed to bind EGL context during "
                  "disposal: 0x%x", eglGetError());
      }
    }

    fl_texture_registrar_unregister_texture(self->texture_registrar,
                                            FL_TEXTURE(self->texture_gl));

    if (self->render_context != NULL) {
      mpv_render_context_free(self->render_context);
      self->render_context = NULL;
    }

    // Detach the output while populate is excluded, so a late callback cannot
    // recreate a render context or access this VideoOutput after teardown.
    texture_gl_release(self->texture_gl);

    // GTK/Flutter may already have a context current on this thread. Restore it
    // before destroying mpv's context, otherwise subsequent UI frames can use
    // the context that we just deleted instead of Flutter's render target.
    if (current_context != EGL_NO_CONTEXT &&
        current_context != self->egl_context) {
      eglMakeCurrent(current_display, current_draw, current_read,
                     current_context);
    } else if (self->egl_display != EGL_NO_DISPLAY) {
      eglMakeCurrent(self->egl_display, EGL_NO_SURFACE, EGL_NO_SURFACE,
                     EGL_NO_CONTEXT);
    }
    // On X11 GTK may use GLX, which is not visible to eglGetCurrentContext().
    // Clear GTK's cached binding so make_current actually restores it.
    if (current_context == EGL_NO_CONTEXT && current_gdk_context != NULL) {
      gdk_gl_context_clear_current();
      gdk_gl_context_make_current(current_gdk_context);
    }
    if (current_gdk_context != NULL) {
      g_object_unref(current_gdk_context);
    }

    if (self->owns_egl_context && self->egl_context != EGL_NO_CONTEXT) {
      eglDestroyContext(self->egl_display, self->egl_context);
    }
    self->egl_context = EGL_NO_CONTEXT;
    self->egl_surface = EGL_NO_SURFACE;
    self->egl_display = EGL_NO_DISPLAY;
    self->owns_egl_context = FALSE;
    texture_gl_unlock(self->texture_gl);
    g_clear_object(&self->texture_gl);
  }
  // S/W
  if (self->texture_sw) {
    if (self->render_context != NULL) {
      mpv_render_context_set_update_callback(self->render_context, NULL, NULL);
    }
    fl_texture_registrar_unregister_texture(self->texture_registrar,
                                            FL_TEXTURE(self->texture_sw));
    g_free(self->pixel_buffer);
    g_object_unref(self->texture_sw);
    if (self->render_context != NULL) {
      mpv_render_context_free(self->render_context);
      self->render_context = NULL;
    }
  }
  
  g_mutex_clear(&self->mutex);
  G_OBJECT_CLASS(video_output_parent_class)->dispose(object);
}

static void video_output_class_init(VideoOutputClass* klass) {
  G_OBJECT_CLASS(klass)->dispose = video_output_dispose;
}

static void video_output_init(VideoOutput* self) {
  self->texture_gl = NULL;
  self->egl_display = EGL_NO_DISPLAY;
  self->egl_context = EGL_NO_CONTEXT;
  self->egl_surface = EGL_NO_SURFACE;
  self->texture_sw = NULL;
  self->pixel_buffer = NULL;
  self->handle = NULL;
  self->render_context = NULL;
  self->width = 0;
  self->height = 0;
  self->configuration = VideoOutputConfiguration{};
  self->texture_update_callback = NULL;
  self->texture_update_callback_context = NULL;
  self->texture_registrar = NULL;
  self->destroyed = FALSE;
  self->render_context_ready = FALSE;
  self->owns_egl_context = FALSE;
  self->texture_frame_source = 0;
  g_mutex_init(&self->mutex);
}

VideoOutput* video_output_new(FlTextureRegistrar* texture_registrar,
                              FlView* view,
                              gint64 handle,
                              VideoOutputConfiguration configuration) {
  VideoOutput* self = VIDEO_OUTPUT(g_object_new(video_output_get_type(), NULL));
  self->texture_registrar = texture_registrar;
  self->handle = (mpv_handle*)handle;
  self->width = CLAMP(configuration.width, 0, G_MAXINT);
  self->height = CLAMP(configuration.height, 0, G_MAXINT);
  self->configuration = configuration;
#ifndef MPV_RENDER_API_TYPE_SW
  // MPV_RENDER_API_TYPE_SW must be available for S/W rendering.
  if (!self->configuration.enable_hardware_acceleration) {
    g_printerr("media_kit: VideoOutput: S/W rendering is not supported.\n");
  }
  self->configuration.enable_hardware_acceleration = TRUE;
#endif
  mpv_set_option_string(self->handle, "video-sync", "audio");
  // Causes frame drops with `pulse` audio output. (SlotSun/dart_simple_live#42)
  // mpv_set_option_string(self->handle, "video-timing-offset", "0");
  gboolean hardware_acceleration_supported = FALSE;
  if (self->configuration.enable_hardware_acceleration) {
    // Flutter's EGL context is only current on the raster thread inside
    // TextureGL's populate callback. Register the texture first and let
    // populate create mpv's render context with a context that shares
    // textures with Flutter's.
    self->texture_gl = texture_gl_new(self);
    if (fl_texture_registrar_register_texture(texture_registrar,
                                              FL_TEXTURE(self->texture_gl))) {
      hardware_acceleration_supported = TRUE;
      g_print("media_kit: VideoOutput: H/W rendering.\n");
      // The Texture widget is not mounted immediately and mpv does not
      // produce frames before its render context exists. Keep requesting
      // frames until the first real video dimensions are known.
      self->texture_frame_source = g_timeout_add(
          16,
          [](gpointer data) -> gboolean {
            VideoOutput* self = (VideoOutput*)data;
            if (g_atomic_int_get(&self->destroyed) || self->texture_gl == NULL) {
              self->texture_frame_source = 0;
              return G_SOURCE_REMOVE;
            }
            if (g_atomic_int_get(&self->render_context_ready) &&
                video_output_get_width(self) > 0 &&
                video_output_get_height(self) > 0) {
              self->texture_frame_source = 0;
              return G_SOURCE_REMOVE;
            }
            fl_texture_registrar_mark_texture_frame_available(
                self->texture_registrar, FL_TEXTURE(self->texture_gl));
            return G_SOURCE_CONTINUE;
          },
          self);
    } else {
      g_printerr("media_kit: VideoOutput: Failed to register texture.\n");
      g_object_unref(self->texture_gl);
      self->texture_gl = NULL;
    }
  }
#ifdef MPV_RENDER_API_TYPE_SW
  if (!hardware_acceleration_supported) {
    g_printerr("media_kit: VideoOutput: S/W rendering.\n");
    // H/W rendering failed. Fallback to S/W rendering.
    self->width = CLAMP(self->width, 0, SW_RENDERING_MAX_WIDTH);
    self->height = CLAMP(self->height, 0, SW_RENDERING_MAX_HEIGHT);
    self->pixel_buffer = g_new0(guint8, SW_RENDERING_PIXEL_BUFFER_SIZE);
    self->texture_gl = NULL;
    self->texture_sw = texture_sw_new(self);
    if (fl_texture_registrar_register_texture(texture_registrar,
                                              FL_TEXTURE(self->texture_sw))) {
      mpv_render_param params[] = {
          {MPV_RENDER_PARAM_API_TYPE, (void*)MPV_RENDER_API_TYPE_SW},
          {MPV_RENDER_PARAM_INVALID, (void*)0},
      };
      if (mpv_render_context_create(&self->render_context, self->handle,
                                    params) == 0) {
        g_atomic_int_set(&self->render_context_ready, TRUE);
        mpv_render_context_set_update_callback(
            self->render_context,
            [](void* data) {
              gdk_threads_add_idle(
                  [](gpointer data) -> gboolean {
                    VideoOutput* self = (VideoOutput*)data;
                    if (g_atomic_int_get(&self->destroyed)) {
                      return FALSE;
                    }
                    g_mutex_lock(&self->mutex);
                    gint64 width = video_output_get_width(self);
                    gint64 height = video_output_get_height(self);
                    if (width > 0 && height > 0) {
                      gint32 size[]{(gint32)width, (gint32)height};
                      gint32 pitch = 4 * (gint32)width;
                      mpv_render_param params[]{
                          {MPV_RENDER_PARAM_SW_SIZE, size},
                          {MPV_RENDER_PARAM_SW_FORMAT, (void*)"rgb0"},
                          {MPV_RENDER_PARAM_SW_STRIDE, &pitch},
                          {MPV_RENDER_PARAM_SW_POINTER, self->pixel_buffer},
                          {MPV_RENDER_PARAM_INVALID, (void*)0},
                      };
                      mpv_render_context_render(self->render_context, params);
                      fl_texture_registrar_mark_texture_frame_available(
                          self->texture_registrar,
                          FL_TEXTURE(self->texture_sw));
                    }
                    g_mutex_unlock(&self->mutex);
                    return FALSE;
                  },
                  data);
            },
            self);
      }
    }
  }
#endif
  return self;
}

gboolean video_output_ensure_render_context(VideoOutput* self) {
  if (g_atomic_int_get(&self->destroyed)) {
    return FALSE;
  }
  if (self->render_context != NULL) {
    return TRUE;
  }

  // Called from TextureGL's populate callback on Flutter's raster thread.
  // Flutter's own OpenGL ES context is current here, so create a context that
  // shares textures with it and bind mpv's renderer to that context.
  EGLDisplay flutter_display = eglGetCurrentDisplay();
  EGLContext flutter_context = eglGetCurrentContext();
  EGLSurface flutter_draw = eglGetCurrentSurface(EGL_DRAW);
  EGLSurface flutter_read = eglGetCurrentSurface(EGL_READ);
  if (flutter_display == EGL_NO_DISPLAY || flutter_context == EGL_NO_CONTEXT) {
    g_printerr("media_kit: VideoOutput: No current EGL context.\n");
    return FALSE;
  }

  EGLint config_id = 0;
  if (!eglQueryContext(flutter_display, flutter_context, EGL_CONFIG_ID,
                       &config_id)) {
    g_printerr("media_kit: VideoOutput: Failed to query EGL config.\n");
    return FALSE;
  }
  EGLint config_attribs[] = {EGL_CONFIG_ID, config_id, EGL_NONE};
  EGLConfig config = NULL;
  EGLint num_configs = 0;
  if (!eglChooseConfig(flutter_display, config_attribs, &config, 1,
                       &num_configs) ||
      num_configs == 0) {
    g_printerr("media_kit: VideoOutput: Failed to choose EGL config.\n");
    return FALSE;
  }

  EGLint context_attribs[] = {EGL_CONTEXT_CLIENT_VERSION, 2, EGL_NONE};
  EGLContext shared_context = eglCreateContext(
      flutter_display, config, flutter_context, context_attribs);
  if (shared_context == EGL_NO_CONTEXT) {
    g_printerr(
        "media_kit: VideoOutput: Failed to create shared EGL context: 0x%x\n",
        eglGetError());
    return FALSE;
  }

  if (!eglMakeCurrent(flutter_display, EGL_NO_SURFACE, EGL_NO_SURFACE,
                      shared_context)) {
    g_printerr(
        "media_kit: VideoOutput: Failed to make shared EGL context current: "
        "0x%x\n",
        eglGetError());
    eglDestroyContext(flutter_display, shared_context);
    return FALSE;
  }

  mpv_opengl_init_params gl_init_params{
      [](auto, auto name) {
        return (void*)eglGetProcAddress(name);
      },
      NULL,
  };
  mpv_render_param params[] = {
      {MPV_RENDER_PARAM_API_TYPE, (void*)MPV_RENDER_API_TYPE_OPENGL},
      {MPV_RENDER_PARAM_OPENGL_INIT_PARAMS, (void*)&gl_init_params},
      {MPV_RENDER_PARAM_INVALID, (void*)0},
      {MPV_RENDER_PARAM_INVALID, (void*)0},
  };
  GdkDisplay* gdk_display = gdk_display_get_default();
  if (gdk_display != NULL && GDK_IS_WAYLAND_DISPLAY(gdk_display)) {
    params[2].type = MPV_RENDER_PARAM_WL_DISPLAY;
    params[2].data = gdk_wayland_display_get_wl_display(gdk_display);
  } else if (gdk_display != NULL && GDK_IS_X11_DISPLAY(gdk_display)) {
    params[2].type = MPV_RENDER_PARAM_X11_DISPLAY;
    params[2].data = gdk_x11_display_get_xdisplay(gdk_display);
  }

  gboolean ok = FALSE;
  if (mpv_render_context_create(&self->render_context, self->handle, params) ==
      0) {
    mpv_render_context_set_update_callback(
        self->render_context,
        [](void* data) {
          VideoOutput* self = (VideoOutput*)data;
          if (g_atomic_int_get(&self->destroyed)) {
            return;
          }
          fl_texture_registrar_mark_texture_frame_available(
              self->texture_registrar, FL_TEXTURE(self->texture_gl));
        },
        self);
    self->egl_display = flutter_display;
    self->egl_context = shared_context;
    self->egl_surface = EGL_NO_SURFACE;
    self->owns_egl_context = TRUE;
    g_atomic_int_set(&self->render_context_ready, TRUE);
    ok = TRUE;
  } else {
    g_printerr("media_kit: VideoOutput: Failed to create mpv_render_context.\n");
    eglDestroyContext(flutter_display, shared_context);
  }

  // Restore Flutter's context for the rest of the populate callback.
  eglMakeCurrent(flutter_display, flutter_draw, flutter_read, flutter_context);
  if (ok) {
    // The initial texture ID only allows Flutter to mount the surface. Opening
    // media before this render context exists makes libmpv reject the video VO.
    video_output_notify_texture_update(self);
  }
  return ok;
}

void video_output_set_texture_update_callback(
    VideoOutput* self,
    TextureUpdateCallback texture_update_callback,
    gpointer texture_update_callback_context) {
  self->texture_update_callback = texture_update_callback;
  self->texture_update_callback_context = texture_update_callback_context;
  // Notify initial dimensions as (1, 1) if |width| & |height| are 0 i.e.
  // texture & video frame size is based on playing file's resolution. This
  // will make sure that `Texture` widget on Flutter's widget tree is actually
  // mounted & |fl_texture_registrar_mark_texture_frame_available| actually
  // invokes the |TextureGL| or |TextureSW| callbacks. Otherwise it will be a
  // never ending deadlock where no video frames are ever rendered.
  gint64 texture_id = video_output_get_texture_id(self);
  if (self->width == 0 || self->height == 0) {
    self->texture_update_callback(texture_id, 1, 1,
                                  g_atomic_int_get(&self->render_context_ready),
                                  self->texture_update_callback_context);
  } else {
    self->texture_update_callback(texture_id, self->width, self->height,
                                  g_atomic_int_get(&self->render_context_ready),
                                  self->texture_update_callback_context);
  }
}

void video_output_set_size(VideoOutput* self, gint64 width, gint64 height) {
  // H/W
  if (self->texture_gl) {
    g_atomic_int_set(&self->width, CLAMP(width, 0, G_MAXINT));
    g_atomic_int_set(&self->height, CLAMP(height, 0, G_MAXINT));
  }
  // S/W
  if (self->texture_sw) {
    g_atomic_int_set(&self->width, CLAMP(width, 0, SW_RENDERING_MAX_WIDTH));
    g_atomic_int_set(&self->height, CLAMP(height, 0, SW_RENDERING_MAX_HEIGHT));
  }
}

mpv_render_context* video_output_get_render_context(VideoOutput* self) {
  return self->render_context;
}

EGLDisplay video_output_get_egl_display(VideoOutput* self) {
  return self->egl_display;
}

EGLContext video_output_get_egl_context(VideoOutput* self) {
  return self->egl_context;
}

EGLSurface video_output_get_egl_surface(VideoOutput* self) {
  return self->egl_surface;
}

guint8* video_output_get_pixel_buffer(VideoOutput* self) {
  return self->pixel_buffer;
}

gint64 video_output_get_width(VideoOutput* self) {
  // Never make synchronous client API calls from mpv's render thread. During
  // stop/unload, its core may itself be waiting for this thread to render.
  // NativeVideoController already supplies videoParams through SetSize.
  return g_atomic_int_get(&self->width);
}

gint64 video_output_get_height(VideoOutput* self) {
  return g_atomic_int_get(&self->height);
}

gint64 video_output_get_texture_id(VideoOutput* self) {
  // H/W
  if (self->texture_gl) {
    return (gint64)self->texture_gl;
  }
  // S/W
  if (self->texture_sw) {
    return (gint64)self->texture_sw;
  }
  g_assert_not_reached();
  return -1;
}

void video_output_notify_texture_update(VideoOutput* self) {
  gint64 id = video_output_get_texture_id(self);
  gint64 width = video_output_get_width(self);
  gint64 height = video_output_get_height(self);
  gpointer context = self->texture_update_callback_context;
  if (self->texture_update_callback != NULL) {
    self->texture_update_callback(id, MAX(width, 1), MAX(height, 1),
                                  g_atomic_int_get(&self->render_context_ready),
                                  context);
  }
}
