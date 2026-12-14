/// Output format for in-game screenshots. The enum name is stored in preferences.
enum ScreenshotFormat {
  png('PNG'),
  jpeg('JPEG'),
  webp('WebP');

  const ScreenshotFormat(this.label);

  final String label;
}
