import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:edna/galaxy_map/star_buffer.dart' show starStrideBytes;
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;

class GalaxySurface extends StatefulWidget {
  const GalaxySurface({super.key, required this.frame, required this.onError});

  final GalaxyFrame frame;
  final void Function(Object error, StackTrace stack) onError;

  @override
  State<GalaxySurface> createState() => _GalaxySurfaceState();
}

class _GalaxySurfaceState extends State<GalaxySurface> {
  _Renderer? _renderer;

  @override
  void initState() {
    super.initState();
    _initialize();
  }

  Future<void> _initialize() async {
    try {
      final library = await gpu.ShaderLibrary.fromAsset(
        'build/shaderbundles/galaxy.shaderbundle',
      );
      if (!mounted) return;
      if (library == null) throw StateError('Galaxy shader bundle unavailable');
      final renderer = _Renderer(library);
      setState(() => _renderer = renderer);
    } catch (error, stack) {
      if (mounted) widget.onError(error, stack);
    }
  }

  @override
  Widget build(final BuildContext context) => CustomPaint(
    painter: _renderer == null ? null : _MapPainter(_renderer!, widget.frame),
  );
}

class _MapPainter extends CustomPainter {
  _MapPainter(this.renderer, this.frame);

  final _Renderer renderer;
  final GalaxyFrame frame;

  @override
  void paint(final Canvas canvas, final Size size) {
    final image = renderer.render(frame);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      Offset.zero & size,
      Paint(),
    );
    image.dispose();
  }

  @override
  bool shouldRepaint(final _MapPainter old) => old.frame != frame;
}

const _cornerBuffer = gpu.VertexBuffer(
  strideInBytes: 8,
  attributes: [
    gpu.VertexAttribute(name: 'corner', format: gpu.VertexFormat.float32x2),
  ],
);

const _regionLayout = gpu.VertexLayout(
  buffers: [
    _cornerBuffer,
    gpu.VertexBuffer(
      strideInBytes: 16,
      stepMode: gpu.VertexStepMode.instance,
      attributes: [
        gpu.VertexAttribute(
          name: 'segment',
          format: gpu.VertexFormat.float32x4,
        ),
      ],
    ),
  ],
);

const _starLayout = gpu.VertexLayout(
  buffers: [
    _cornerBuffer,
    gpu.VertexBuffer(
      strideInBytes: starStrideBytes,
      stepMode: gpu.VertexStepMode.instance,
      attributes: [
        gpu.VertexAttribute(
          name: 'positionTime',
          format: gpu.VertexFormat.float32x4,
        ),
        gpu.VertexAttribute(
          name: 'starColor',
          format: gpu.VertexFormat.float32x4,
          offsetInBytes: 16,
        ),
      ],
    ),
  ],
);

const _overviewLayout = gpu.VertexLayout(
  buffers: [
    _cornerBuffer,
    gpu.VertexBuffer(
      strideInBytes: 28,
      stepMode: gpu.VertexStepMode.instance,
      attributes: [
        gpu.VertexAttribute(
          name: 'position',
          format: gpu.VertexFormat.float32x3,
        ),
        gpu.VertexAttribute(
          name: 'color',
          format: gpu.VertexFormat.float32x4,
          offsetInBytes: 12,
        ),
      ],
    ),
  ],
);

/// Draw into Impeller's shared image surface. The surface owns the textures
/// and keeps each one alive until Flutter has finished displaying its frame.
class _Renderer {
  _Renderer(final gpu.ShaderLibrary library) {
    for (final name in GalaxyLayer.values.map((final l) => l.shader).toSet()) {
      final vertex = library['${name}Vertex']!;
      final fragment = library['${name}Fragment']!;
      if (name == GalaxyLayer.nebula.shader) {
        _nebulaSlot = fragment.getUniformSlot('nebulaAtlas');
      }
      _pipelines[name] = (
        pipeline: gpu.gpuContext.createRenderPipeline(
          vertex,
          fragment,
          vertexLayout: switch (name) {
            'Stars' => _starLayout,
            'Overview' => _overviewLayout,
            'Regions' => _regionLayout,
            _ => null,
          },
        ),
        slot: vertex.getUniformSlot('Frame'),
      );
    }
  }

  final _pipelines =
      <String, ({gpu.RenderPipeline pipeline, gpu.UniformSlot slot})>{};
  final _uniforms = gpu.gpuContext.createHostBuffer(blockLengthInBytes: 4096);
  // The buffer survives camera motion and is released with the CPU data.
  final _buffers = Expando<gpu.BufferView>();
  final _screen = gpu.ColorBlendEquation(
    destinationColorBlendFactor: gpu.BlendFactor.oneMinusSourceColor,
  );
  final _overview = gpu.ColorBlendEquation(
    sourceColorBlendFactor: gpu.BlendFactor.sourceAlpha,
  );
  final _alpha = gpu.ColorBlendEquation();
  final _firstStroke = gpu.StencilConfig(
    compareFunction: gpu.CompareFunction.equal,
    depthStencilPassOperation: gpu.StencilOperation.incrementClamp,
  );
  final _noStencil = gpu.StencilConfig();
  late final gpu.UniformSlot _nebulaSlot;
  final _nebulaSampler = gpu.SamplerOptions(
    minFilter: gpu.MinMagFilter.linear,
    magFilter: gpu.MinMagFilter.linear,
  );
  gpu.Texture? _nebulaTexture;
  gpu.GpuImageSurface? _surface;
  gpu.Texture? _multisample;
  gpu.Texture? _regionStencil;

  gpu.BufferView _buffer(final Float32List data) {
    final cached = _buffers[data];
    if (cached != null) return cached;
    final buffer = gpu.gpuContext.createDeviceBufferWithCopy(
      ByteData.sublistView(data),
    );
    final view = gpu.BufferView(
      buffer,
      offsetInBytes: 0,
      lengthInBytes: data.lengthInBytes,
    );
    _buffers[data] = view;
    return view;
  }

  ui.Image render(final GalaxyFrame scene) {
    final context = gpu.gpuContext;
    final atlas = scene.nebulaAtlas;
    if (atlas != null && _nebulaTexture == null) {
      _nebulaTexture = context.createTexture(
        gpu.StorageMode.devicePrivate,
        atlas.width,
        atlas.height,
        enableRenderTargetUsage: false,
      )..overwrite(ByteData.sublistView(atlas.pixels));
    }
    // Impeller caches framebuffer attachments with the colour texture.
    // Keep them stable through zooms and release the mask with the layer.
    final useStencil =
        scene.regionBoundaries != null &&
        context.defaultDepthStencilFormat != gpu.PixelFormat.unknown;
    if (useStencil != (_regionStencil != null)) {
      _surface = null;
      _multisample = null;
      _regionStencil = null;
    }
    final surface = _surface ??= context.createImageSurface(
      scene.width,
      scene.height,
    );
    if (scene.width != surface.width || scene.height != surface.height) {
      surface.resize(scene.width, scene.height);
      _multisample = null;
      _regionStencil = null;
    }
    if (context.doesSupportOffscreenMSAA) {
      _multisample ??= context.createTexture(
        gpu.StorageMode.deviceTransient,
        scene.width,
        scene.height,
        format: surface.format,
        sampleCount: 4,
        enableShaderReadUsage: false,
      );
    }
    if (useStencil) {
      _regionStencil ??= context.createTexture(
        gpu.StorageMode.deviceTransient,
        scene.width,
        scene.height,
        format: context.defaultDepthStencilFormat,
        sampleCount: _multisample == null ? 1 : 4,
        enableShaderReadUsage: false,
      );
    }
    final frame = surface.acquireNextFrame();
    try {
      final commands = context.createCommandBuffer();
      final pass = commands.createRenderPass(
        gpu.RenderTarget.singleColor(
          gpu.ColorAttachment(
            texture: _multisample ?? frame.colorTexture,
            resolveTexture: _multisample == null ? null : frame.colorTexture,
            storeAction: _multisample == null
                ? gpu.StoreAction.store
                : gpu.StoreAction.multisampleResolve,
          ),
          depthStencilAttachment: _regionStencil != null
              ? gpu.DepthStencilAttachment(texture: _regionStencil!)
              : null,
        ),
      );
      _uniforms.reset();
      final corners = _buffer(quad);
      scene.draw((final layer, final vertices, final count, final uniforms) {
        final program = _pipelines[layer.shader]!;
        pass.clearBindings();
        pass.bindPipeline(program.pipeline);
        if (useStencil && scene.fadingRegions) {
          pass.setStencilConfig(
            layer == GalaxyLayer.regions ? _firstStroke : _noStencil,
          );
        }
        pass.bindUniform(
          program.slot,
          _uniforms.emplace(ByteData.sublistView(uniforms)),
        );
        if (layer == GalaxyLayer.nebula) {
          pass.bindTexture(
            _nebulaSlot,
            _nebulaTexture!,
            sampler: _nebulaSampler,
          );
        }
        pass.setColorBlendEnable(layer != GalaxyLayer.background);
        pass.setColorBlendEquation(
          layer.isOverview
              ? _overview
              : layer == GalaxyLayer.systems
              ? _screen
              : _alpha,
        );
        final lines = layer == GalaxyLayer.grid;
        pass.setPrimitiveType(
          lines ? gpu.PrimitiveType.line : gpu.PrimitiveType.triangleStrip,
        );
        pass.bindVertexBuffer(lines ? _buffer(vertices) : corners);
        if (layer.instanced) {
          pass.bindVertexBuffer(_buffer(vertices), slot: 1);
          pass.draw(4, instanceCount: count);
        } else {
          pass.draw(count);
        }
      });
      frame.present(commands);
      commands.submit();
      return surface.currentImage!;
    } finally {
      frame.discard();
    }
  }
}
