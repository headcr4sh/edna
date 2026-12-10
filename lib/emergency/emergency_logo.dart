/// The logo of an emergency service as an image: kept on disk and asked
/// for again once a day where E.D.N.A. runs as an app (a client app asks its
/// server); from the E.D.N.A. server, which keeps them, in the web client.
/// See `LogoCache`.
library;

export 'emergency_logo_io.dart'
    if (dart.library.js_interop) 'emergency_logo_web.dart';
