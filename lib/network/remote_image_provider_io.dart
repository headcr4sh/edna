import 'dart:ui' show Codec, ImmutableBuffer;

import 'package:edna/network/remote_image.dart';
import 'package:edna/network/remote_images.dart';
import 'package:flutter/foundation.dart' show SynchronousFuture;
import 'package:material_ui/material_ui.dart';

/// [image] from [RemoteImages.instance], decoded no wider than [width] if
/// given.
ImageProvider remoteImageProvider(final RemoteImage image, {final int? width}) {
  final cached = CachedRemoteImage(image, RemoteImages.instance);
  return width == null
      ? cached
      : ResizeImage(cached, width: width, policy: ResizeImagePolicy.fit);
}

/// [image] as [cache] has it; fails if there is none.
class CachedRemoteImage extends ImageProvider<CachedRemoteImage> {
  const CachedRemoteImage(this.image, this.cache);

  final RemoteImage image;
  final RemoteImages cache;

  @override
  Future<CachedRemoteImage> obtainKey(final ImageConfiguration configuration) =>
      SynchronousFuture(this);

  @override
  ImageStreamCompleter loadImage(
    final CachedRemoteImage key,
    final ImageDecoderCallback decode,
  ) => MultiFrameImageStreamCompleter(codec: _codec(decode), scale: 1);

  Future<Codec> _codec(final ImageDecoderCallback decode) async {
    final bytes = await cache.image(image, keptFirst: true);
    if (bytes == null) throw StateError('No image $image to be had.');
    return decode(await ImmutableBuffer.fromUint8List(bytes));
  }

  @override
  bool operator ==(final Object other) =>
      other is CachedRemoteImage &&
      other.image == image &&
      other.cache == cache;

  @override
  int get hashCode => Object.hash(image, cache);
}
