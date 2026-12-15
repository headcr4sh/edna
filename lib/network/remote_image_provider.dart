/// A [RemoteImage] as an image: kept on disk where E.D.N.A. runs as an app
/// (a client app asks its server), see `RemoteImages`; from the E.D.N.A.
/// server, which keeps it, in the web client.
library;

export 'remote_image_provider_io.dart'
    if (dart.library.js_interop) 'remote_image_provider_web.dart';
