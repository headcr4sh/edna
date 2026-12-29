import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:edna/render/map_gpu.dart';
import 'package:flutter_gpu/gpu.dart' as gpu;

Future<MapGpu> createDevice(
  String bundle,
  Iterable<Program> programs,
  bool msaa, {
  bool warm = false,
}) async {
  final library = await gpu.ShaderLibrary.fromAsset(
    'build/shaderbundles/$bundle.shaderbundle',
  );
  if (library == null) throw StateError('Missing $bundle shader bundle');
  final device = _Device(
    library,
    programs,
    msaa && gpu.gpuContext.doesSupportOffscreenMSAA,
  );
  if (warm) device.warmUp(depth: programs.any((p) => p.depth != DepthTest.off));
  return device;
}

gpu.VertexBuffer _layout(List<Attribute> attributes, {bool instance = false}) {
  int stride = 0;
  final fields = <gpu.VertexAttribute>[];
  for (final (name, n) in attributes) {
    fields.add(
      gpu.VertexAttribute(
        name: name,
        offsetInBytes: stride,
        format: switch (n) {
          2 => gpu.VertexFormat.float32x2,
          3 => gpu.VertexFormat.float32x3,
          4 => gpu.VertexFormat.float32x4,
          _ => throw ArgumentError.value(n),
        },
      ),
    );
    stride += 4 * n;
  }
  return gpu.VertexBuffer(
    attributes: fields,
    strideInBytes: stride,
    stepMode: instance
        ? gpu.VertexStepMode.instance
        : gpu.VertexStepMode.vertex,
  );
}

// Flutter GPU's HostBuffer checks whether the aligned start fits in its
// current block, even when the rest of the uniform would run past the end.
// Switch blocks ourselves and let each HostBuffer rotate its in-flight frames.
final class _Uniforms {
  static const _blockSize = 4096;
  final _alignment = gpu.gpuContext.minimumUniformByteAlignment;
  final _blocks = <gpu.HostBuffer>[];
  int _block = -1;
  int _nextOffset = 0;

  void reset() {
    _block = -1;
  }

  gpu.BufferView emplace(ByteData data) {
    if (_block < 0 || _nextOffset + data.lengthInBytes > _blockSize) {
      _block++;
      if (_block == _blocks.length) {
        _blocks.add(
          gpu.gpuContext.createHostBuffer(blockLengthInBytes: _blockSize),
        );
      }
      _blocks[_block].reset();
    }
    final view = _blocks[_block].emplace(data);
    final end = view.offsetInBytes + view.lengthInBytes;
    _nextOffset = ((end + _alignment - 1) ~/ _alignment) * _alignment;
    return view;
  }
}

class _Device implements MapGpu {
  _Device(
    gpu.ShaderLibrary library,
    Iterable<Program> programs,
    this.multisampled,
  ) {
    for (final p in programs) {
      final vertex = library['${p.vertex ?? p.name}Vertex']!;
      final fragment = library['${p.name}Fragment']!;
      _pipelines[p] = (
        pipeline: gpu.gpuContext.createRenderPipeline(
          vertex,
          fragment,
          vertexLayout: gpu.VertexLayout(
            buffers: [
              _layout(p.attributes),
              if (p.instances.isNotEmpty) _layout(p.instances, instance: true),
            ],
          ),
        ),
        slot: vertex.getUniformSlot('Frame'),
        fragment: p.fragmentBlock == null
            ? null
            : fragment.getUniformSlot(p.fragmentBlock!),
        texture: p.sampler == null ? null : fragment.getUniformSlot(p.sampler!),
      );
    }
  }
  @override
  final bool multisampled;
  final _pipelines =
      <
        Program,
        ({
          gpu.RenderPipeline pipeline,
          gpu.UniformSlot slot,
          gpu.UniformSlot? fragment,
          gpu.UniformSlot? texture,
        })
      >{};
  // Impeller can defer driver compilation until the first submitted draw.
  // Degenerate primitives exercise the pipelines without drawing a scene.
  void warmUp({required bool depth}) {
    final vertices = Float32List(16);
    final pixel = (width: 1, height: 1, pixels: Uint8List(4));
    render(4, 4, depth: depth, (submit) {
      for (final entry in _pipelines.entries) {
        final p = entry.key;
        final binding = entry.value;
        final instanced = p.instances.isNotEmpty;
        final n = binding.slot.sizeInBytes! ~/ 4;
        submit(
          p,
          vertices,
          instanced ? 1 : 4,
          Float32List(n)..fillRange(0, n, 1),
          instances: instanced ? vertices : null,
          fragment: binding.fragment == null
              ? null
              : Float32List(binding.fragment!.sizeInBytes! ~/ 4),
          texture: p.sampler == null ? null : pixel,
        );
      }
    }).dispose();
  }

  final _textures = Expando<gpu.Texture>();
  @override
  void dispose() {
    _surface = null;
    _multisample = null;
    _attachment = null;
  }

  final _uniforms = _Uniforms();
  // The buffer survives camera motion and is released with the CPU data.
  final _buffers = Expando<gpu.BufferView>();
  final _screen = gpu.ColorBlendEquation(
    destinationColorBlendFactor: gpu.BlendFactor.oneMinusSourceColor,
  );
  final _straight = gpu.ColorBlendEquation(
    sourceColorBlendFactor: gpu.BlendFactor.sourceAlpha,
  );
  final _alpha = gpu.ColorBlendEquation();
  final _firstStroke = gpu.StencilConfig(
    compareFunction: gpu.CompareFunction.equal,
    depthStencilPassOperation: gpu.StencilOperation.incrementClamp,
  );
  final _noStencil = gpu.StencilConfig();
  final _sampler = gpu.SamplerOptions(
    minFilter: gpu.MinMagFilter.linear,
    magFilter: gpu.MinMagFilter.linear,
  );
  gpu.GpuImageSurface? _surface;
  gpu.Texture? _multisample;
  gpu.Texture? _attachment;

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

  @override
  ui.Image render(
    int width,
    int height,
    void Function(Submit) draw, {
    bool depth = false,
    bool stencil = false,
  }) {
    final context = gpu.gpuContext;
    final attach =
        (depth || stencil) &&
        context.defaultDepthStencilFormat != gpu.PixelFormat.unknown;
    if (depth && !attach) throw StateError('Missing depth attachment');
    if (attach != (_attachment != null)) {
      _surface = null;
      _multisample = null;
      _attachment = null;
    }
    final surface = _surface ??= context.createImageSurface(width, height);
    if (width != surface.width || height != surface.height) {
      surface.resize(width, height);
      _multisample = null;
      _attachment = null;
    }
    if (multisampled) {
      _multisample ??= context.createTexture(
        gpu.StorageMode.deviceTransient,
        width,
        height,
        format: surface.format,
        sampleCount: 4,
        enableShaderReadUsage: false,
      );
    }
    if (attach) {
      _attachment ??= context.createTexture(
        gpu.StorageMode.deviceTransient,
        width,
        height,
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
          depthStencilAttachment: _attachment != null
              ? gpu.DepthStencilAttachment(texture: _attachment!)
              : null,
        ),
      );
      _uniforms.reset();
      Program? previous;
      bool? previousStencil;

      draw((
        program,
        vertices,
        count,
        uniforms, {
        instances,
        fragment,
        texture,
        stencil = false,
      }) {
        if (count == 0) return;
        final Program(:blend, :depth, :lines) = program;
        final binding = _pipelines[program]!;
        if (program.batchInstances && previous == program) {
          pass.bindVertexBuffer(_buffer(instances!), slot: 1);
          pass.draw(4, instanceCount: count);
          return;
        }
        pass.clearBindings();
        // Rebinding the pipeline or its fixed state invalidates Impeller's
        // cached pipeline descriptor. clearBindings only clears resources.
        if (attach && stencil != previousStencil) {
          pass.setStencilConfig(stencil ? _firstStroke : _noStencil);
          previousStencil = stencil;
        }
        if (program != previous) {
          pass.bindPipeline(binding.pipeline);
          pass.setCullMode(
            program.cullBackFaces ? gpu.CullMode.backFace : gpu.CullMode.none,
          );
          if (program.cullBackFaces) {
            pass.setWindingOrder(gpu.WindingOrder.counterClockwise);
          }
          if (attach) {
            pass.setDepthWriteEnable(depth == DepthTest.write);
            pass.setDepthCompareOperation(
              depth == DepthTest.off
                  ? gpu.CompareFunction.always
                  : gpu.CompareFunction.greaterEqual,
            );
          }
          previous = program;
          pass.setColorBlendEnable(blend != Compositing.opaque);
          pass.setColorBlendEquation(switch (blend) {
            Compositing.straight => _straight,
            Compositing.screen => _screen,
            _ => _alpha,
          });
          pass.setPrimitiveType(
            lines ? gpu.PrimitiveType.line : gpu.PrimitiveType.triangleStrip,
          );
        }
        pass.bindUniform(
          binding.slot,
          _uniforms.emplace(ByteData.sublistView(uniforms)),
        );
        if (fragment != null) {
          pass.bindUniform(
            binding.fragment!,
            _uniforms.emplace(ByteData.sublistView(fragment)),
          );
        }
        if (texture != null) {
          final image = _textures[texture.pixels] ??= (context.createTexture(
            gpu.StorageMode.devicePrivate,
            texture.width,
            texture.height,
            enableRenderTargetUsage: false,
          )..overwrite(ByteData.sublistView(texture.pixels)));
          pass.bindTexture(binding.texture!, image, sampler: _sampler);
        }
        pass.bindVertexBuffer(_buffer(vertices));
        if (instances != null) {
          pass.bindVertexBuffer(_buffer(instances), slot: 1);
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
