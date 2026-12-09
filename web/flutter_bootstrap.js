{{flutter_js}}
{{flutter_build_config}}

// Fonts for characters the bundled fonts lack, and the engine's default font,
// come from the E.D.N.A. server that delivered this page, never from Google
// Fonts: see tool/web_fallback_fonts.cmake.
_flutter.loader.load({
  config: {
    fontFallbackBaseUrl: '/fonts/fallback/',
  },
});
