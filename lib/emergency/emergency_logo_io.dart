import 'dart:ui' show Codec, ImmutableBuffer;

import 'package:edna/emergency/emergency_services.dart';
import 'package:edna/emergency/logo_cache.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';

export 'package:edna/emergency/emergency_logo_web.dart' show emergencyLogoPath;

/// The logo from [LogoCache.instance], decoded no larger than shown (at up
/// to 3x).
ImageProvider emergencyLogo(final EmergencyService service) => ResizeImage(
  CachedLogo(service, LogoCache.instance),
  width: 360,
  policy: ResizeImagePolicy.fit,
);

/// The logo of [service] as [cache] has it; fails if there is none.
class CachedLogo extends ImageProvider<CachedLogo> {
  const CachedLogo(this.service, this.cache);

  final EmergencyService service;
  final LogoCache cache;

  @override
  Future<CachedLogo> obtainKey(final ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    final CachedLogo key,
    final ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _codec(decode), scale: 1);

  Future<Codec> _codec(final ImageDecoderCallback decode) async {
    final bytes = await cache.logo(service);
    if (bytes == null) {
      throw StateError('No logo of ${service.name} to be had.');
    }
    return decode(await ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(final Object other) =>
      other is CachedLogo &&
      other.service.id == service.id &&
      other.cache == cache;

  @override
  int get hashCode => Object.hash(service.id, cache);
}
