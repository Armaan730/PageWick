import 'dart:ffi';
import 'dart:io';
import 'dart:ui';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../app/theme/windows_accent.dart';

/// How Windows itself looks, and PageWick's window. Only call these on Windows.

/// The accent colour chosen in Windows' Settings, or its blue if that can't
/// be read.
WindowsAccent readWindowsAccent() {
  // Eight colours of four bytes: red, green, blue, unused. The last is for
  // something else.
  const bytes = 32;
  final key = r'Software\Microsoft\Windows\CurrentVersion\Explorer\Accent'
      .toNativeUtf16();
  final name = 'AccentPalette'.toNativeUtf16();
  final data = calloc<Uint8>(bytes);
  final size = calloc<Uint32>()..value = bytes;
  try {
    final result = RegGetValue(
      HKEY_CURRENT_USER,
      PCWSTR(key),
      PCWSTR(name),
      RRF_RT_REG_BINARY,
      null,
      data,
      size,
    );
    if (result != ERROR_SUCCESS || size.value != bytes) return windowsBlue;
    return windowsAccentFrom([
      for (var i = 0; i < 28; i += 4)
        Color.fromARGB(255, data[i], data[i + 1], data[i + 2]),
    ]);
  } finally {
    malloc.free(key);
    malloc.free(name);
    calloc
      ..free(data)
      ..free(size);
  }
}

/// Whether Windows draws the window's edge and its menu [dark].
void setWindowDark(bool dark) {
  final window = _window;
  if (window == null) return;
  final value = calloc<Uint32>()..value = dark ? 1 : 0;
  try {
    DwmSetWindowAttribute(
      window,
      DWMWA_USE_IMMERSIVE_DARK_MODE,
      value,
      sizeOf<Uint32>(),
    );
  } on WindowsException {
    // Not in this Windows.
  } finally {
    calloc.free(value);
  }
}

/// PageWick's window, found once: the one of the runner's kind that belongs
/// to this process.
final HWND? _window = () {
  final kind = 'FLUTTER_RUNNER_WIN32_WINDOW'.toNativeUtf16();
  final owner = calloc<Uint32>();
  try {
    HWND? window;
    while (true) {
      window = FindWindowEx(null, window, PCWSTR(kind), null).value;
      if (window.address == 0) return null;
      GetWindowThreadProcessId(window, owner);
      if (owner.value == pid) return window;
    }
  } finally {
    malloc.free(kind);
    calloc.free(owner);
  }
}();
