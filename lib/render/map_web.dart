import 'dart:js_interop';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui_web' as ui_web;
import 'package:edna/render/map_gpu.dart';
import 'package:flutter/services.dart';
import 'package:web/web.dart' as web;

typedef _GL = web.WebGL2RenderingContext;
Future<MapGpu> createDevice(
  String bundle,
  Iterable<Program> programs,
  bool msaa, {
  bool warm = false,
}) async {
  final canvas = web.OffscreenCanvas(1, 1);
  final gl =
      canvas.getContext(
            'webgl2',
            web.WebGLContextAttributes(
              antialias: msaa,
              alpha: true,
              depth: true,
              stencil: true,
            ),
          )
          as _GL?;
  if (gl == null) throw StateError('WebGL2 unavailable');
  final device = _Device(canvas, gl);
  final dir = bundle == 'galaxy' ? 'assets/galaxy' : 'assets';
  final cache = <String, Future<String>>{};
  Future<String> load(String file) => cache.putIfAbsent(file, () async {
    var text = await rootBundle.loadString('$dir/$file');
    for (final match in RegExp(r'#include "([^"]+)"').allMatches(text)) {
      text = text.replaceAll(match[0]!, await load(match[1]!));
    }
    return text;
  });
  await Future.wait(
    programs.map((p) async {
      device._sources[p] = await Future.wait([
        load('${(p.vertex ?? p.name).toLowerCase()}.vert'),
        load('${p.name.toLowerCase()}.frag'),
      ]);
    }),
  );
  device._initialize();
  return device;
}

class _Device implements MapGpu {
  _Device(this.canvas, this.gl) {
    canvas.addEventListener(
      'webglcontextlost',
      ((web.Event e) {
        e.preventDefault();
      }).toJS,
    );
    canvas.addEventListener(
      'webglcontextrestored',
      ((web.Event e) {
        if (!_disposed) _initialize();
      }).toJS,
    );
  }
  final web.OffscreenCanvas canvas;
  final _GL gl;
  final _sources = <Program, List<String>>{};
  final _programs = <Program, web.WebGLProgram>{};
  final _buffers = <Float32List, web.WebGLBuffer>{};
  final _textures = <Uint8List, web.WebGLTexture>{};
  late List<web.WebGLBuffer> _uniforms;
  bool _disposed = false;
  ui.Image? _last;
  @override
  bool get multisampled => gl.getContextAttributes()?.antialias ?? false;

  void _initialize() {
    _buffers.clear();
    _textures.clear();
    _uniforms = [gl.createBuffer()!, gl.createBuffer()!];
    _sources.forEach(_compile);
    gl.depthFunc(_GL.GEQUAL);
    gl.clearDepth(0);
    gl.stencilFunc(_GL.EQUAL, 0, 0xff);
    gl.stencilOp(_GL.KEEP, _GL.KEEP, _GL.INCR);
  }

  void _compile(Program p, List<String> sources) {
    final name = p.name;
    final program = gl.createProgram()!;
    for (final (index, type) in [
      _GL.VERTEX_SHADER,
      _GL.FRAGMENT_SHADER,
    ].indexed) {
      final shader = gl.createShader(type)!;
      final defines = p.pointsOnWeb ? '#define WEB_GL_POINTS 1\n' : '';
      gl.shaderSource(
        shader,
        '#version 300 es\nprecision highp float;\n#define EDNA_WEB 1\n$defines${sources[index]}',
      );
      gl.compileShader(shader);
      if (!(gl.getShaderParameter(shader, _GL.COMPILE_STATUS) as JSBoolean)
          .toDart) {
        throw StateError('$name: ${gl.getShaderInfoLog(shader)}');
      }
      gl.attachShader(program, shader);
      gl.deleteShader(shader);
    }

    final inputs = [if (!p.pointsOnWeb) ...p.attributes, ...p.instances];
    for (final (i, field) in inputs.indexed) {
      gl.bindAttribLocation(program, i, field.$1);
    }
    gl.linkProgram(program);
    if (!(gl.getProgramParameter(program, _GL.LINK_STATUS) as JSBoolean)
        .toDart) {
      throw StateError('$name: ${gl.getProgramInfoLog(program)}');
    }
    gl.uniformBlockBinding(
      program,
      gl.getUniformBlockIndex(program, 'Frame'),
      0,
    );

    if (p.fragmentBlock != null) {
      gl.uniformBlockBinding(
        program,
        gl.getUniformBlockIndex(program, p.fragmentBlock!),
        1,
      );
    }
    _programs[p] = program;
  }

  void _texture(Pixels atlas) {
    final cached = _textures[atlas.pixels];
    if (cached != null) {
      gl.bindTexture(_GL.TEXTURE_2D, cached);
      return;
    }
    gl.activeTexture(_GL.TEXTURE0);
    gl.bindTexture(
      _GL.TEXTURE_2D,
      _textures[atlas.pixels] = gl.createTexture()!,
    );
    gl.texParameteri(_GL.TEXTURE_2D, _GL.TEXTURE_MIN_FILTER, _GL.LINEAR);
    gl.texParameteri(_GL.TEXTURE_2D, _GL.TEXTURE_MAG_FILTER, _GL.LINEAR);
    gl.texParameteri(_GL.TEXTURE_2D, _GL.TEXTURE_WRAP_S, _GL.CLAMP_TO_EDGE);
    gl.texParameteri(_GL.TEXTURE_2D, _GL.TEXTURE_WRAP_T, _GL.CLAMP_TO_EDGE);
    gl.texImage2D(
      _GL.TEXTURE_2D,
      0,
      _GL.RGBA8,
      atlas.width.toJS,
      atlas.height.toJS,
      0.toJS,
      _GL.RGBA,
      _GL.UNSIGNED_BYTE,
      atlas.pixels.toJS,
    );
  }

  void _bind(final Float32List data) {
    final buffer = _buffers[data];
    if (buffer != null) {
      gl.bindBuffer(_GL.ARRAY_BUFFER, buffer);
      return;
    }
    gl.bindBuffer(_GL.ARRAY_BUFFER, _buffers[data] = gl.createBuffer()!);
    gl.bufferData(_GL.ARRAY_BUFFER, data.toJS, _GL.STATIC_DRAW);
  }

  void _stream(int index, Float32List data) {
    gl.bindBuffer(_GL.UNIFORM_BUFFER, _uniforms[index]);
    gl.bufferData(_GL.UNIFORM_BUFFER, data.toJS, _GL.STREAM_DRAW);
    gl.bindBufferBase(_GL.UNIFORM_BUFFER, index, _uniforms[index]);
  }

  @override
  ui.Image render(
    int width,
    int height,
    void Function(Submit) draw, {
    bool depth = false,
    bool stencil = false,
  }) {
    if (gl.isContextLost() && _last != null) return _last!.clone();
    if (canvas.width != width) canvas.width = width;
    if (canvas.height != height) canvas.height = height;
    gl.viewport(0, 0, width, height);
    gl.depthMask(true);
    gl.clear(
      _GL.COLOR_BUFFER_BIT | _GL.DEPTH_BUFFER_BIT | _GL.STENCIL_BUFFER_BIT,
    );
    final used = <Float32List>{};
    final images = <Uint8List>{};
    Program? previous;
    int enabled = 0;
    draw((
      p,
      vertices,
      count,
      frame, {
      instances,
      fragment,
      texture,
      stencil = false,
    }) {
      if (count == 0) return;
      final Program(:blend, :depth, :lines) = p;
      final changed = previous != p;
      final reuse = !changed && p.batchInstances;
      previous = p;
      if (changed) {
        gl.useProgram(_programs[p]);
        if (p.cullBackFaces) {
          gl.enable(_GL.CULL_FACE);
        } else {
          gl.disable(_GL.CULL_FACE);
        }
      }
      if (!reuse) {
        _stream(0, frame);
        if (fragment != null) _stream(1, fragment);
        if (texture != null) {
          images.add(texture.pixels);
          _texture(texture);
        }
      }
      if (stencil) gl.enable(_GL.STENCIL_TEST);
      if (changed) {
        if (depth == DepthTest.off) {
          gl.disable(_GL.DEPTH_TEST);
        } else {
          gl.enable(_GL.DEPTH_TEST);
        }
        gl.depthMask(depth == DepthTest.write);
        if (blend == Compositing.opaque) {
          gl.disable(_GL.BLEND);
        } else {
          gl.enable(_GL.BLEND);
          gl.blendFuncSeparate(
            blend == Compositing.straight ? _GL.SRC_ALPHA : _GL.ONE,
            blend == Compositing.screen
                ? _GL.ONE_MINUS_SRC_COLOR
                : _GL.ONE_MINUS_SRC_ALPHA,
            _GL.ONE,
            _GL.ONE_MINUS_SRC_ALPHA,
          );
        }
      }
      int index = 0;
      void bind(Float32List data, List<Attribute> attrs, int divisor) {
        used.add(data);
        _bind(data);
        final stride = attrs.fold<int>(0, (n, f) => n + 4 * f.$2);
        int offset = 0;
        for (final (_, size) in attrs) {
          if (index >= enabled) gl.enableVertexAttribArray(index);
          gl.vertexAttribPointer(index, size, _GL.FLOAT, false, stride, offset);
          if (changed) gl.vertexAttribDivisor(index, divisor);
          index++;
          offset += size * 4;
        }
      }

      final slots =
          (p.pointsOnWeb ? 0 : p.attributes.length) + p.instances.length;
      while (enabled > slots) {
        gl.disableVertexAttribArray(--enabled);
      }
      if (p.pointsOnWeb) {
        bind(instances!, p.instances, 0);
        gl.drawArrays(_GL.POINTS, 0, count);
      } else {
        if (reuse) {
          index = p.attributes.length;
        } else {
          bind(vertices, p.attributes, 0);
        }
        if (instances != null) {
          bind(instances, p.instances, 1);
          gl.drawArraysInstanced(_GL.TRIANGLE_STRIP, 0, 4, count);
        } else {
          gl.drawArrays(lines ? _GL.LINES : _GL.TRIANGLE_STRIP, 0, count);
        }
      }
      enabled = index;
      if (stencil) gl.disable(_GL.STENCIL_TEST);
    });
    while (enabled > 0) {
      gl.disableVertexAttribArray(--enabled);
    }
    _buffers.removeWhere((data, b) {
      if (used.contains(data)) return false;
      gl.deleteBuffer(b);
      return true;
    });
    _textures.removeWhere((data, t) {
      if (images.contains(data)) return false;
      gl.deleteTexture(t);
      return true;
    });
    // Transfer the GPU frame directly to Flutter without a pixel readback.
    final image =
        ui_web.createImageFromImageBitmap(canvas.transferToImageBitmap())
            as ui.Image;
    _last?.dispose();
    _last = image.clone();
    return image;
  }

  @override
  void dispose() {
    _disposed = true;
    _last?.dispose();
    for (var value in _programs.values) {
      gl.deleteProgram(value);
    }
    for (var value in _buffers.values) {
      gl.deleteBuffer(value);
    }
    for (var value in _textures.values) {
      gl.deleteTexture(value);
    }
    for (var value in _uniforms) {
      gl.deleteBuffer(value);
    }
    canvas.width = canvas.height = 1;
  }
}
