import 'dart:ffi';
import 'dart:io' show File, Platform;
import 'dart:typed_data';

import 'package:ffi/ffi.dart' show calloc;
import 'package:path/path.dart' as path;

/// A DEFLATE block boundary inside a gzip file. The next block can refer to
/// the preceding 32 KiB and can start in the last byte already downloaded.
typedef GzipPoint = ({
  int offset,
  int bits,
  int value,
  int crc,
  int length,
  Uint8List window,
});

// z_stream from zlib.h. In particular, unsigned long is 32 bits on Windows.
final class _Stream extends Struct {
  external Pointer<Uint8> nextIn;
  @UnsignedInt()
  external int availIn;
  @UnsignedLong()
  external int totalIn;
  external Pointer<Uint8> nextOut;
  @UnsignedInt()
  external int availOut;
  @UnsignedLong()
  external int totalOut;
  external Pointer<Char> message;
  external Pointer<Void> state;
  external Pointer<Void> alloc;
  external Pointer<Void> free;
  external Pointer<Void> opaque;
  @Int()
  external int dataType;
  @UnsignedLong()
  external int adler;
  @UnsignedLong()
  external int reserved;
}

typedef _Z = Pointer<_Stream>;
final _lib = DynamicLibrary.open(
  Platform.isWindows
      ? path.join(
          File(Platform.resolvedExecutable).parent.path,
          'edna_zlib.dll',
        )
      : Platform.isMacOS || Platform.isIOS
      ? '/usr/lib/libz.dylib'
      : Platform.isAndroid
      ? 'libz.so'
      : 'libz.so.1',
);
final _version = _lib
    .lookupFunction<Pointer<Char> Function(), Pointer<Char> Function()>(
      'zlibVersion',
    );
final _init = _lib
    .lookupFunction<
      Int Function(_Z, Int, Pointer<Char>, Int),
      int Function(_Z, int, Pointer<Char>, int)
    >('inflateInit2_');
final _inflate = _lib
    .lookupFunction<Int Function(_Z, Int), int Function(_Z, int)>('inflate');
final _prime = _lib
    .lookupFunction<Int Function(_Z, Int, Int), int Function(_Z, int, int)>(
      'inflatePrime',
    );
final _dictionary = _lib
    .lookupFunction<
      Int Function(_Z, Pointer<Uint8>, UnsignedInt),
      int Function(_Z, Pointer<Uint8>, int)
    >('inflateSetDictionary');
final _window = _lib
    .lookupFunction<
      Int Function(_Z, Pointer<Uint8>, Pointer<UnsignedInt>),
      int Function(_Z, Pointer<Uint8>, Pointer<UnsignedInt>)
    >('inflateGetDictionary');
final _end = _lib.lookupFunction<Int Function(_Z), int Function(_Z)>(
  'inflateEnd',
);
final _crc32 = _lib
    .lookupFunction<
      UnsignedLong Function(UnsignedLong, Pointer<Uint8>, UnsignedInt),
      int Function(int, Pointer<Uint8>, int)
    >('crc32');

/// Streaming gzip reader for a single Spansh dump. zlib's Z_BLOCK exposes
/// restart points that dart:io's gzip converter does not expose.
final class CatalogueGzip {
  CatalogueGzip(GzipPoint? point)
    : offset = point?.offset ?? 0,
      _length = point?.length ?? 0,
      _crc = point?.crc ?? 0,
      _resumed = point != null {
    try {
      _check(
        _init(_z, point == null ? 31 : -15, _version(), sizeOf<_Stream>()),
      );
      if (point != null) {
        _check(_prime(_z, point.bits, point.value));
        _out.asTypedList(32768).setAll(0, point.window);
        _check(_dictionary(_z, _out, point.window.length));
      }
    } on Object {
      close();
      rethrow;
    }
  }

  static const _size = 65536;
  final _z = calloc<_Stream>();
  final _in = calloc<Uint8>(_size);
  final _out = calloc<Uint8>(_size);
  final _sizeOut = calloc<UnsignedInt>();
  int offset;
  int _length;
  // Kept here, not read from the stream's adler: zlib-ng, which replaces
  // zlib on Fedora and others, updates that only at the end of the stream.
  int _crc;
  final bool _resumed;
  int _last = 0;
  bool _ended = false;
  final _trailer = BytesBuilder();

  void close() {
    if (_z.ref.state != nullptr) _end(_z);
    calloc.free(_sizeOut);
    calloc.free(_out);
    calloc.free(_in);
    calloc.free(_z);
  }

  static void _check(int result) {
    if (result != 0) throw FormatException('Spansh gzip error $result');
  }

  /// Only between blocks, excluding the end of the last block.
  bool get atBoundary => !_ended && (_z.ref.dataType & 192) == 128;

  GzipPoint checkpoint() {
    assert(atBoundary);
    final bits = _z.ref.dataType & 7;
    _check(_window(_z, _out, _sizeOut));
    return (
      offset: offset,
      bits: bits,
      value: _last >> (8 - bits),
      crc: _crc,
      length: _length,
      window: Uint8List.fromList(_out.asTypedList(_sizeOut.value)),
    );
  }

  /// Each output view is valid only until the next iteration or checkpoint.
  Iterable<Uint8List> decode(Uint8List bytes) sync* {
    var pos = 0;
    final z = _z.ref;
    while (pos < bytes.length && !_ended) {
      final n = (bytes.length - pos).clamp(0, _size);
      _in.asTypedList(n).setRange(0, n, bytes, pos);
      z.nextIn = _in;
      z.availIn = n;
      do {
        z.nextOut = _out;
        z.availOut = _size;
        final before = z.availIn;
        final status = _inflate(_z, 5); // Z_BLOCK
        final used = before - z.availIn;
        pos += used;
        offset += used;
        if (used > 0) _last = bytes[pos - 1];
        final count = _size - z.availOut;
        if (status == 1) {
          _ended = true;
        } else {
          _check(status);
        }
        if (count != 0) {
          _crc = _crc32(_crc, _out, count);
          _length += count;
          yield _out.asTypedList(count);
        }
      } while (z.availIn > 0 && !_ended);
    }
    if (pos < bytes.length) {
      if (!_resumed || _trailer.length + bytes.length - pos > 8) {
        throw const FormatException('Unexpected data after Spansh gzip stream');
      }
      _trailer.add(Uint8List.sublistView(bytes, pos));
    }
  }

  void finish() {
    if (!_ended) throw const FormatException('Incomplete Spansh gzip stream');
    // zlib verifies the trailer on a fresh download. After a raw DEFLATE
    // restart, continue the saved checksum and check the same trailer here.
    if (_resumed) {
      final trailer = ByteData.sublistView(_trailer.takeBytes());
      if (trailer.lengthInBytes != 8 ||
          trailer.getUint32(0, Endian.little) != _crc ||
          trailer.getUint32(4, Endian.little) != (_length & 0xffffffff)) {
        throw const FormatException('Invalid resumed Spansh gzip checksum');
      }
    }
  }
}
