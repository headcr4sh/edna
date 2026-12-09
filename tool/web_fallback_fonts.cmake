# Puts the fonts the Flutter web engine loads at runtime - its default font and
# the fallbacks for characters the bundled fonts lack - into the web client, so
# that browsers load them from the E.D.N.A. server and never from Google Fonts.
#
#   cmake -DPROJECT_DIR=<repository> -DOUTPUT=<web build> -P tool/web_fallback_fonts.cmake
#
# Run by tool/build_webclient.cmake. The engine asks for paths below
# `fontFallbackBaseUrl` (set to `/fonts/fallback/` in web/flutter_bootstrap.js);
# the list is read from the built engine itself, so it follows Flutter
# upgrades. The files are fetched once, on the build machine, from the place
# the engine would fetch them otherwise, and kept in build/web_fallback_fonts.

if(NOT PROJECT_DIR OR NOT OUTPUT)
  message(FATAL_ERROR "PROJECT_DIR and OUTPUT must be set")
endif()

set(ENGINE "${OUTPUT}/main.dart.js")
set(SOURCE_URL "https://fonts.gstatic.com/s")
set(CACHE_DIR "${PROJECT_DIR}/build/web_fallback_fonts")
set(TARGET_DIR "${OUTPUT}/fonts/fallback")

if(NOT EXISTS "${ENGINE}")
  message(WARNING "E.D.N.A. web fonts: no ${ENGINE}, nothing to do")
  return()
endif()

file(READ "${ENGINE}" ENGINE_JS)
# Such as "roboto/v32/KFOmCnqEu92Fr1Me4GZLCzYlKw.woff2" or
# "notocoloremoji/v39/Yq6P-...-aXxcn.0.woff2".
string(REGEX MATCHALL "\"[a-z0-9]+/v[0-9]+/[^\" ]+\\.(woff2|woff|ttf|otf)\""
       QUOTED "${ENGINE_JS}")
unset(ENGINE_JS)
set(FONTS "")
foreach(quoted IN LISTS QUOTED)
  string(REPLACE "\"" "" font "${quoted}")
  list(APPEND FONTS "${font}")
endforeach()
list(REMOVE_DUPLICATES FONTS)
list(LENGTH FONTS COUNT)
if(COUNT EQUAL 0)
  message(WARNING "E.D.N.A. web fonts: found no font paths in the engine; "
                  "has Flutter changed how it names them?")
  return()
endif()

set(FETCHED 0)
set(FAILED "")
foreach(font IN LISTS FONTS)
  set(cached "${CACHE_DIR}/${font}")
  if(NOT EXISTS "${cached}")
    file(DOWNLOAD "${SOURCE_URL}/${font}" "${cached}.part"
         STATUS status TLS_VERIFY ON TIMEOUT 60)
    list(GET status 0 code)
    if(code EQUAL 0)
      file(RENAME "${cached}.part" "${cached}")
      math(EXPR FETCHED "${FETCHED} + 1")
    else()
      file(REMOVE "${cached}.part")
      list(APPEND FAILED "${font}")
      continue()
    endif()
  endif()
  if(NOT EXISTS "${TARGET_DIR}/${font}")
    get_filename_component(dir "${TARGET_DIR}/${font}" DIRECTORY)
    file(COPY "${cached}" DESTINATION "${dir}")
  endif()
endforeach()

# The licence goes with the fonts.
configure_file("${PROJECT_DIR}/assets/fonts/WebFallbackFonts-OFL.txt"
               "${TARGET_DIR}/OFL.txt" COPYONLY)

list(LENGTH FAILED FAILED_COUNT)
if(FAILED_COUNT GREATER 0)
  # The web client still never asks Google: characters of the missing fonts
  # show as boxes instead.
  list(GET FAILED 0 first)
  message(WARNING "E.D.N.A. web fonts: ${FAILED_COUNT} of ${COUNT} fonts "
                  "could not be fetched (first: ${first}); build again when "
                  "online.")
else()
  message(STATUS "E.D.N.A. web fonts: ${COUNT} fonts in place "
                 "(${FETCHED} fetched)")
endif()
