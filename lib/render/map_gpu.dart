import 'dart:typed_data';
import 'dart:ui';

import 'package:edna/render/map_native.dart'
    if (dart.library.js_interop) 'package:edna/render/map_web.dart';

enum Compositing { opaque, alpha, straight, screen }

enum DepthTest { off, write, read }

typedef Attribute = (String, int);
typedef Pixels = ({int width, int height, Uint8List pixels});

/// A shader pair and its packed float streams. Only the second buffer
/// advances per instance. Uniform blocks use the same std140 layout on both APIs.
final class Program {
  const Program(
    this.name,
    this.attributes, {
    this.instances = const [],
    this.fragmentBlock,
    this.sampler,
    this.vertex,
    this.pointsOnWeb = false,
    this.blend = Compositing.alpha,
    this.depth = DepthTest.off,
    this.lines = false,
    this.cullBackFaces = false,
    this.batchInstances = false,
  });
  final String name;
  final List<Attribute> attributes;
  final List<Attribute> instances;
  final String? fragmentBlock, sampler, vertex;
  final bool pointsOnWeb, lines, cullBackFaces;

  /// Consecutive draws only change the instance buffer. The base mesh,
  /// uniforms and render state stay fixed for the entire batch.
  final bool batchInstances;
  final Compositing blend;
  final DepthTest depth;
}

typedef Submit =
    void Function(
      Program program,
      Float32List vertices,
      int count,
      Float32List frame, {
      Float32List? instances,
      Float32List? fragment,
      Pixels? texture,
      bool stencil,
    });

abstract interface class MapGpu {
  // A device belongs to one view. Hand the prepared device (or its pending
  // creation) to the first consumer, never share a mutable render target.
  static final _ready = <String, ({bool msaa, Future<MapGpu> device})>{};

  static Future<void> prepare(
    String bundle,
    Iterable<Program> programs, {
    bool msaa = true,
  }) async {
    if (_ready.containsKey(bundle)) return;
    final device = createDevice(bundle, programs, msaa, warm: true);
    _ready[bundle] = (msaa: msaa, device: device);
    try {
      await device;
    } catch (_) {
      // Retry on demand so the view's normal fallback handles unavailable GPUs.
      if (_ready[bundle]?.device == device) _ready.remove(bundle);
    }
  }

  static Future<MapGpu> create(
    String bundle,
    Iterable<Program> programs, {
    bool msaa = true,
  }) async {
    final prepared = _ready.remove(bundle);
    if (prepared != null) {
      if (prepared.msaa == msaa) return prepared.device;
      (await prepared.device).dispose();
    }
    return createDevice(bundle, programs, msaa);
  }

  bool get multisampled;
  Image render(
    int width,
    int height,
    void Function(Submit) draw, {
    bool depth = false,
    bool stencil = false,
  });
  void dispose();
}
