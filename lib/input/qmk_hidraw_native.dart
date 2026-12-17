import 'dart:ffi' as ffi;

import 'package:ffi/ffi.dart' show StringUtf8Pointer, calloc;

import 'device_lights.dart' show LightException, LightStatus;
import 'libc_linux.dart';
import 'qmk_via.dart' show HidPort, viaReportSize;

/// hidraw is there on Linux, where `dart:ffi` is.
const bool hidrawSupported = true;

// open(2) flags and errno values with a known meaning here.
const int _oReadWrite = 0x0002;
const int _oNonBlock = 0x0800;
const int _oCloseExec = 0x80000;
const int _ePerm = 1;
const int _eAgain = 11;
const int _eAcces = 13;

/// Opens the hidraw device file [node], such as `/dev/hidraw8`, for
/// reports without waiting; throws a [LightException] where it cannot.
HidPort openHidraw(final String node) {
  final path = node.toNativeUtf8();
  final fd = Libc.open(path, _oReadWrite | _oNonBlock | _oCloseExec);
  final error = fd < 0 ? libcErrno() : 0;
  calloc.free(path);
  if (fd >= 0) return _Hidraw(fd);
  throw LightException(
    error == _eAcces || error == _ePerm
        ? LightStatus.noAccess
        : LightStatus.failed,
    'errno $error',
  );
}

class _Hidraw implements HidPort {
  _Hidraw(this._fd);

  int _fd;

  /// The report number and a report.
  final ffi.Pointer<ffi.Uint8> _buffer = calloc<ffi.Uint8>(viaReportSize + 1);

  /// The interface of VIA has no numbered reports: the report number, the
  /// first byte hidraw expects, is 0.
  @override
  void write(final List<int> report) {
    _buffer[0] = 0;
    for (var i = 0; i < viaReportSize; i++) {
      _buffer[i + 1] = i < report.length ? report[i] : 0;
    }
    final written = Libc.write(_fd, _buffer, viaReportSize + 1);
    if (written < 0) {
      throw LightException(LightStatus.failed, 'errno ${libcErrno()}');
    }
  }

  @override
  List<int>? read() {
    final count = Libc.read(_fd, _buffer, viaReportSize + 1);
    if (count >= 0) return [for (var i = 0; i < count; i++) _buffer[i]];
    final error = libcErrno();
    if (error == _eAgain) return null;
    throw LightException(LightStatus.failed, 'errno $error');
  }

  @override
  void close() {
    if (_fd < 0) return;
    Libc.close(_fd);
    _fd = -1;
    calloc.free(_buffer);
  }
}
