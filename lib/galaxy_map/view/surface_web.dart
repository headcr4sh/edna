import 'dart:js_interop';
import 'dart:typed_data';

import 'package:edna/galaxy_map/star_buffer.dart' show starStrideBytes;
import 'package:edna/galaxy_map/view/nebulae.dart';
import 'package:edna/galaxy_map/view/scene.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

typedef _GL = web.WebGL2RenderingContext;

class GalaxySurface extends StatefulWidget {
  const GalaxySurface({super.key, required this.frame, required this.onError});

  final GalaxyFrame frame;
  final void Function(Object error, StackTrace stack) onError;

  @override
  State<GalaxySurface> createState() => _GalaxySurfaceState();
}

class _GalaxySurfaceState extends State<GalaxySurface> {
  _Renderer? _renderer;
  web.HTMLCanvasElement? _canvas;
  late final _lost = ((web.Event event) {
    event.preventDefault();
    _renderer = null;
  }).toJS;
  late final _restored = ((web.Event _) => _initialize()).toJS;

  @override
  Widget build(final BuildContext context) => HtmlElementView.fromTagName(
    tagName: 'canvas',
    onElementCreated: (final element) {
      final canvas = element as web.HTMLCanvasElement;
      _canvas = canvas;
      // Flutter handles all input, including clicks on labels above this canvas.
      canvas.style.pointerEvents = 'none';
      canvas.addEventListener('webglcontextlost', _lost);
      canvas.addEventListener('webglcontextrestored', _restored);
      _initialize();
    },
  );

  Future<void> _initialize() async {
    final canvas = _canvas!;
    try {
      final renderer = await _Renderer.create(canvas);
      if (!mounted) {
        renderer.dispose();
        return;
      }
      _renderer = renderer;
      renderer.render(widget.frame);
    } catch (error, stack) {
      if (mounted) widget.onError(error, stack);
    }
  }

  @override
  void didUpdateWidget(final GalaxySurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.frame != oldWidget.frame) _renderer?.render(widget.frame);
  }

  @override
  void dispose() {
    _canvas?.removeEventListener('webglcontextlost', _lost);
    _canvas?.removeEventListener('webglcontextrestored', _restored);
    _renderer?.dispose();
    super.dispose();
  }
}

class _Renderer {
  _Renderer(this.canvas, this.gl);

  final web.HTMLCanvasElement canvas;
  final _GL gl;
  final _programs = <String, web.WebGLProgram>{};
  final _buffers = <Float32List, web.WebGLBuffer>{};
  late final _uniforms = gl.createBuffer()!;
  web.WebGLTexture? _nebulaTexture;

  static Future<_Renderer> create(final web.HTMLCanvasElement canvas) async {
    final gl =
        canvas.getContext(
              'webgl2',
              web.WebGLContextAttributes(
                antialias: true,
                alpha: false,
                depth: false,
                stencil: true,
              ),
            )
            as _GL?;
    if (gl == null) throw StateError('WebGL2 unavailable');
    final renderer = _Renderer(canvas, gl);
    await Future.wait(
      GalaxyLayer.values.map((final l) => l.shader).toSet().map(renderer._load),
    );
    gl.enable(_GL.BLEND);
    gl.bindBufferBase(_GL.UNIFORM_BUFFER, 0, renderer._uniforms);
    return renderer;
  }

  Future<void> _load(final String name) async {
    final path = 'assets/galaxy/${name.toLowerCase()}';
    final sources = await Future.wait([
      rootBundle.loadString('$path.vert'),
      rootBundle.loadString('$path.frag'),
    ]);
    final program = gl.createProgram()!;
    for (final (index, type) in [
      _GL.VERTEX_SHADER,
      _GL.FRAGMENT_SHADER,
    ].indexed) {
      final shader = gl.createShader(type)!;
      final defines = name == 'Overview' ? '#define WEB_GL_POINTS 1\n' : '';
      gl.shaderSource(
        shader,
        '#version 300 es\nprecision highp float;\n$defines${sources[index]}',
      );
      gl.compileShader(shader);
      if (!(gl.getShaderParameter(shader, _GL.COMPILE_STATUS) as JSBoolean)
          .toDart) {
        throw StateError('$name: ${gl.getShaderInfoLog(shader)}');
      }
      gl.attachShader(program, shader);
      gl.deleteShader(shader);
    }
    if (name == 'Overview') {
      gl.bindAttribLocation(program, 0, 'position');
      gl.bindAttribLocation(program, 1, 'color');
    } else {
      gl.bindAttribLocation(program, 0, name == 'Grid' ? 'line' : 'corner');
      if (name == 'Stars') {
        gl.bindAttribLocation(program, 1, 'positionTime');
        gl.bindAttribLocation(program, 2, 'starColor');
      } else if (name == 'Regions') {
        gl.bindAttribLocation(program, 1, 'segment');
      }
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
    if (name == GalaxyLayer.nebula.shader) {
      gl.useProgram(program);
      gl.uniform1i(gl.getUniformLocation(program, 'nebulaAtlas'), 0);
    }
    _programs[name] = program;
  }

  // This canvas keeps unit zero bound to the immutable atlas. A restored
  // context gets a new renderer and uploads the atlas on its first use.
  void _uploadNebulaAtlas(final NebulaAtlas atlas) {
    gl.activeTexture(_GL.TEXTURE0);
    gl.bindTexture(_GL.TEXTURE_2D, _nebulaTexture = gl.createTexture()!);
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

  void render(final GalaxyFrame scene) {
    if (gl.isContextLost()) return;
    final atlas = scene.nebulaAtlas;
    if (atlas != null && _nebulaTexture == null) {
      _uploadNebulaAtlas(atlas);
    }
    // Keep GPU buffers for the visible cells, even when the order changes.
    _buffers.removeWhere((vertices, buffer) {
      if (vertices == quad ||
          vertices == scene.grid.vertices ||
          vertices == scene.regionBoundaries ||
          vertices == scene.overview?.clouds ||
          vertices == scene.overview?.stars ||
          scene.systems.contains(vertices)) {
        return false;
      }
      gl.deleteBuffer(buffer);
      return true;
    });
    if (canvas.width != scene.width) canvas.width = scene.width;
    if (canvas.height != scene.height) canvas.height = scene.height;
    gl.viewport(0, 0, scene.width, scene.height);
    if (scene.fadingRegions) {
      gl.clear(_GL.STENCIL_BUFFER_BIT);
      gl.stencilFunc(_GL.EQUAL, 0, 0xff);
      gl.stencilOp(_GL.KEEP, _GL.KEEP, _GL.INCR);
    }
    gl.enableVertexAttribArray(0);
    scene.draw((final layer, final vertices, final count, final uniforms) {
      gl.useProgram(_programs[layer.shader]);
      gl.bindBuffer(_GL.UNIFORM_BUFFER, _uniforms);
      gl.bufferData(_GL.UNIFORM_BUFFER, uniforms.toJS, _GL.STREAM_DRAW);
      gl.blendFunc(
        layer.isOverview ? _GL.SRC_ALPHA : _GL.ONE,
        layer == GalaxyLayer.systems
            ? _GL.ONE_MINUS_SRC_COLOR
            : _GL.ONE_MINUS_SRC_ALPHA,
      );
      if (layer.isOverview) {
        _bind(vertices);
        gl.enableVertexAttribArray(1);
        gl.vertexAttribPointer(0, 3, _GL.FLOAT, false, 28, 0);
        gl.vertexAttribPointer(1, 4, _GL.FLOAT, false, 28, 12);
        gl.vertexAttribDivisor(1, 0);
        gl.drawArrays(_GL.POINTS, 0, count);
        gl.disableVertexAttribArray(1);
        return;
      }
      final lines = layer == GalaxyLayer.grid;
      _bind(lines ? vertices : quad);
      gl.vertexAttribPointer(0, lines ? 4 : 2, _GL.FLOAT, false, 0, 0);
      if (layer.instanced) {
        final stars = layer == GalaxyLayer.systems;
        final mask = layer == GalaxyLayer.regions && scene.fadingRegions;
        if (mask) gl.enable(_GL.STENCIL_TEST);
        _bind(vertices);
        gl.enableVertexAttribArray(1);
        final stride = stars ? starStrideBytes : 16;
        gl.vertexAttribPointer(1, 4, _GL.FLOAT, false, stride, 0);
        gl.vertexAttribDivisor(1, 1);
        if (stars) {
          gl.enableVertexAttribArray(2);
          gl.vertexAttribPointer(2, 4, _GL.FLOAT, false, stride, 16);
          gl.vertexAttribDivisor(2, 1);
        }
        gl.drawArraysInstanced(_GL.TRIANGLE_STRIP, 0, 4, count);
        if (mask) gl.disable(_GL.STENCIL_TEST);
        gl.disableVertexAttribArray(1);
        if (stars) gl.disableVertexAttribArray(2);
      } else {
        gl.drawArrays(lines ? _GL.LINES : _GL.TRIANGLE_STRIP, 0, count);
      }
    });
  }

  void dispose() {
    for (final program in _programs.values) {
      gl.deleteProgram(program);
    }
    for (final buffer in _buffers.values) {
      gl.deleteBuffer(buffer);
    }
    gl.deleteBuffer(_uniforms);
    gl.deleteTexture(_nebulaTexture);
  }
}
