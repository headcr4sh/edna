/// An image of the internet which E.D.N.A. shows but does not bundle: the
/// logo of a rescue group, the image of a Galnet article. Only an instance
/// which may talk to the internet fetches it from [source]; clients ask
/// their E.D.N.A. server for it at [path]. Both keep it on disk, see
/// `RemoteImages`; the web client leaves it to the browser.
final class RemoteImage {
  const RemoteImage(this.path, this.source, {this.maxAge});

  /// Where the E.D.N.A. server hands it out, e.g. `/galnet/images/NewsImageMap`,
  /// and where it is kept on disk (below `images`).
  final String path;

  /// Where it is on the internet.
  final Uri source;

  /// How long a kept copy is believed without asking whether it changed;
  /// `null` for an image which never changes: kept for good.
  final Duration? maxAge;

  @override
  bool operator ==(final Object other) =>
      other is RemoteImage && other.path == path;

  @override
  int get hashCode => path.hashCode;

  @override
  String toString() => path;
}

/// The token of this browser, which the server hands images to paired
/// clients only by; set by the web client, see `WebClientConnection.token`.
String? Function()? remoteImageToken;
