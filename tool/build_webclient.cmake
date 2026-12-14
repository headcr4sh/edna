# Builds the web client E.D.N.A. servers deliver to browsers, if it is missing
# or older than its sources: build/webclient.
#
#   cmake -DPROJECT_DIR=<repository> [-DFLUTTER=<flutter>] -P tool/build_webclient.cmake
#
# Run by `make webclient` and by the CMake builds of the desktop apps, so that
# an assembled desktop app always carries an up to date web client. Set the
# environment variable EDNA_SKIP_WEBCLIENT to skip it, e.g. for builds without
# a Flutter SDK for the web.

if(NOT PROJECT_DIR)
  message(FATAL_ERROR "PROJECT_DIR is not set")
endif()
if(DEFINED ENV{EDNA_SKIP_WEBCLIENT})
  message(STATUS "E.D.N.A. web client: skipped (EDNA_SKIP_WEBCLIENT)")
  return()
endif()

set(OUTPUT "${PROJECT_DIR}/build/webclient")
set(STAMP "${OUTPUT}/index.html")

if(NOT FLUTTER)
  # Windows runs the batch file; the shell script beside it is for others.
  if(CMAKE_HOST_WIN32)
    set(FLUTTER_SCRIPT "flutter.bat")
  else()
    set(FLUTTER_SCRIPT "flutter")
  endif()
  if(DEFINED ENV{FLUTTER_ROOT} AND EXISTS "$ENV{FLUTTER_ROOT}/bin/${FLUTTER_SCRIPT}")
    set(FLUTTER "$ENV{FLUTTER_ROOT}/bin/${FLUTTER_SCRIPT}")
  else()
    set(FLUTTER ${FLUTTER_SCRIPT})
  endif()
endif()

file(GLOB_RECURSE SOURCES
  "${PROJECT_DIR}/lib/*" "${PROJECT_DIR}/web/*" "${PROJECT_DIR}/assets/*"
  "${PROJECT_DIR}/l10n.yaml")
list(APPEND SOURCES "${PROJECT_DIR}/pubspec.yaml" "${PROJECT_DIR}/pubspec.lock")

set(STALE FALSE)
if(NOT EXISTS "${STAMP}")
  set(STALE TRUE)
else()
  foreach(source IN LISTS SOURCES)
    if(EXISTS "${source}" AND "${source}" IS_NEWER_THAN "${STAMP}")
      set(STALE TRUE)
      break()
    endif()
  endforeach()
endif()

if(NOT STALE)
  message(STATUS "E.D.N.A. web client: up to date")
  # Fonts a run without internet could not fetch are tried again.
  include("${CMAKE_CURRENT_LIST_DIR}/web_fallback_fonts.cmake")
  return()
endif()

message(STATUS "E.D.N.A. web client: building")
# Servers are usually without internet: every resource is local.
execute_process(
  COMMAND "${FLUTTER}" build web -t lib/main_web.dart --release
          --no-web-resources-cdn --pwa-strategy=none -o "${OUTPUT}"
  WORKING_DIRECTORY "${PROJECT_DIR}"
  RESULT_VARIABLE RESULT)
if(NOT RESULT EQUAL 0)
  # The desktop app still works without it, browsers are told so.
  message(WARNING "E.D.N.A. web client: the build failed (${RESULT}); "
                  "the app is assembled without an up to date web client.")
endif()

# The fonts the engine loads at runtime, served by E.D.N.A. instead of Google
# Fonts, see web/flutter_bootstrap.js.
include("${CMAKE_CURRENT_LIST_DIR}/web_fallback_fonts.cmake")
