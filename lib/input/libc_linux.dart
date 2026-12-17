import 'dart:ffi' as ffi;

import 'package:ffi/ffi.dart' show Utf8;

/// The error number of the last failed C library call, see `errno(3)`.
///
/// Only meaningful directly after a call which reported failure.
int libcErrno() => Libc.errnoLocation().value;

/// The libc functions E.D.N.A. calls on Linux (uinput, the X52 over usbfs, hidraw),
/// resolved lazily on first use.
abstract final class Libc {
  static final ffi.DynamicLibrary _process = ffi.DynamicLibrary.process();

  /// `int open(const char *path, int flags)`
  static final int Function(ffi.Pointer<Utf8> path, int flags) open = _process
      .lookupFunction<
        ffi.Int32 Function(ffi.Pointer<Utf8>, ffi.Int32),
        int Function(ffi.Pointer<Utf8>, int)
      >('open');

  /// `int ioctl(int fd, unsigned long request, int value)`
  ///
  /// `ioctl` is variadic, so a separate signature is needed for every type of
  /// argument.
  static final int Function(int fd, int request, int value) ioctlValue =
      _process.lookupFunction<
        ffi.Int32 Function(ffi.Int32, ffi.UnsignedLong, ffi.Int32),
        int Function(int, int, int)
      >('ioctl');

  /// `int ioctl(int fd, unsigned long request, void *argument)`
  static final int Function(int fd, int request, ffi.Pointer<ffi.Void> argument)
  ioctlPointer = _process
      .lookupFunction<
        ffi.Int32 Function(ffi.Int32, ffi.UnsignedLong, ffi.Pointer<ffi.Void>),
        int Function(int, int, ffi.Pointer<ffi.Void>)
      >('ioctl');

  /// `ssize_t write(int fd, const void *buffer, size_t count)`
  static final int Function(int fd, ffi.Pointer<ffi.Uint8> buffer, int count)
  write = _process
      .lookupFunction<
        ffi.IntPtr Function(ffi.Int32, ffi.Pointer<ffi.Uint8>, ffi.Size),
        int Function(int, ffi.Pointer<ffi.Uint8>, int)
      >('write');

  /// `ssize_t read(int fd, void *buffer, size_t count)`
  static final int Function(int fd, ffi.Pointer<ffi.Uint8> buffer, int count)
  read = _process
      .lookupFunction<
        ffi.IntPtr Function(ffi.Int32, ffi.Pointer<ffi.Uint8>, ffi.Size),
        int Function(int, ffi.Pointer<ffi.Uint8>, int)
      >('read');

  /// `int close(int fd)`
  static final int Function(int fd) close = _process
      .lookupFunction<ffi.Int32 Function(ffi.Int32), int Function(int)>(
        'close',
      );

  /// `int *__errno_location(void)`
  ///
  /// The address of the thread local `errno`, which `dart:ffi` does not
  /// expose.
  static final ffi.Pointer<ffi.Int32> Function() errnoLocation = _process
      .lookupFunction<
        ffi.Pointer<ffi.Int32> Function(),
        ffi.Pointer<ffi.Int32> Function()
      >('__errno_location');
}
