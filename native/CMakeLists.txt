cmake_minimum_required(VERSION 3.18)
project(anishka_source_worker LANGUAGES C)

# Pinned upstream sources, shared by desktop and every Android ABI. Do not
# enable QJS_BUILD_LIBC: scripts only get the HTTP bridge provided by Dart.
set(archive "${CMAKE_CURRENT_SOURCE_DIR}/../third_party/quickjs-ng/quickjs-amalgam.zip")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${archive}")
file(SHA256 "${archive}" digest)
if(NOT digest STREQUAL "755a7a2f1c432402e31d7b7e903be09ce30d73a3be6ed4c9f219e1c0621946c7")
  message(FATAL_ERROR "Unexpected QuickJS-ng source archive")
endif()
set(qjs_dir "${CMAKE_CURRENT_BINARY_DIR}/quickjs-ng")
file(ARCHIVE_EXTRACT INPUT "${archive}" DESTINATION "${qjs_dir}")

set(CMAKE_C_STANDARD 11)
set(CMAKE_C_STANDARD_REQUIRED ON)
add_executable(anishka_source_worker source_worker.c "${qjs_dir}/quickjs-amalgam.c")
target_include_directories(anishka_source_worker PRIVATE "${qjs_dir}")
target_compile_definitions(anishka_source_worker PRIVATE QUICKJS_NG_BUILD _GNU_SOURCE)
if(MSVC)
  target_compile_options(anishka_source_worker PRIVATE /utf-8 /experimental:c11atomics)
  target_compile_definitions(anishka_source_worker PRIVATE _CRT_SECURE_NO_WARNINGS)
  # Keep strict diagnostics on our bridge without hundreds of conversion
  # warnings from the unmodified upstream amalgamation in every CI run.
  set_source_files_properties(source_worker.c PROPERTIES COMPILE_OPTIONS "/WX")
  set_source_files_properties("${qjs_dir}/quickjs-amalgam.c" PROPERTIES COMPILE_OPTIONS "/w")
  # Leave space for native frames beyond the 1 MiB JS stack limit.
  target_link_options(anishka_source_worker PRIVATE /STACK:8388608)
else()
  target_compile_options(anishka_source_worker PRIVATE -funsigned-char)
  set_source_files_properties(source_worker.c PROPERTIES COMPILE_OPTIONS "-Wall;-Werror")
  find_package(Threads REQUIRED)
  target_link_libraries(anishka_source_worker PRIVATE Threads::Threads m)
endif()

if(ANDROID)
  # The package manager extracts lib*.so into the executable, read-only
  # nativeLibraryDir. This is a PIE executable, never loaded via JNI.
  set_target_properties(anishka_source_worker PROPERTIES
    OUTPUT_NAME libanishka_source_worker.so
    RUNTIME_OUTPUT_DIRECTORY "${CMAKE_LIBRARY_OUTPUT_DIRECTORY}")
endif()
