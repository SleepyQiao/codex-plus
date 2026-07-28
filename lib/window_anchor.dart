import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';
import 'package:win32/win32.dart';

import 'toolbar_metrics.dart';

class WindowBounds {
  const WindowBounds({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final int left;
  final int top;
  final int right;
  final int bottom;

  int get width => right - left;
  int get height => bottom - top;

  static WindowBounds? fromMap(Object? value) {
    if (value is! Map) {
      return null;
    }
    final map = value.cast<Object?, Object?>();
    int read(String key) => (map[key] as num?)?.round() ?? 0;
    return WindowBounds(
      left: read('left'),
      top: read('top'),
      right: read('right'),
      bottom: read('bottom'),
    );
  }
}

class ToolbarPlacement {
  const ToolbarPlacement({
    required this.left,
    required this.top,
  });

  final double left;
  final double top;
}

class _WindowProcessIdentity {
  const _WindowProcessIdentity({
    required this.name,
    required this.path,
  });

  final String name;
  final String path;
}

class CodexWindowAnchor {
  static const int _swpNoSize = 0x0001;
  static const int _swpNoActivate = 0x0010;
  static const int _swHide = 0;
  static const int _swShownoactivate = 4;
  static const _macosChannel = MethodChannel('follow_codex/window_anchor');

  Future<int?> findCodexWindow() async {
    if (Platform.isMacOS) {
      return _invokeMacInt('findCodexWindow');
    }
    if (!Platform.isWindows) {
      return null;
    }

    final result = calloc<IntPtr>();
    try {
      final callback =
          NativeCallable<Uint32 Function(IntPtr, IntPtr)>.isolateLocal(
        (int hwnd, int lParam) {
          if (hwnd == 0 || IsWindowVisible(hwnd) == 0 || IsIconic(hwnd) != 0) {
            return TRUE;
          }

          final bounds = _boundsForWindowWindows(hwnd);
          final title = _windowTitle(hwnd);
          final identity = _windowProcessIdentity(hwnd);
          if (looksLikeCodexWindowIdentity(
                title: title,
                processName: identity.name,
                processPath: identity.path,
              ) &&
              bounds != null &&
              hasMainWindowSize(bounds) &&
              !_isCurrentProcessWindow(hwnd)) {
            result.value = hwnd;
            return FALSE;
          }

          return TRUE;
        },
        exceptionalReturn: FALSE,
      );

      try {
        EnumWindows(callback.nativeFunction, 0);
      } finally {
        callback.close();
      }

      return result.value == 0 ? null : result.value;
    } finally {
      calloc.free(result);
    }
  }

  Future<bool> hasAnyCodexWindow() async {
    if (Platform.isMacOS) {
      return _invokeMacBool('hasAnyCodexWindow');
    }
    if (!Platform.isWindows) {
      return false;
    }

    final found = calloc<Bool>();
    try {
      final callback =
          NativeCallable<Uint32 Function(IntPtr, IntPtr)>.isolateLocal(
        (int hwnd, int lParam) {
          final identity = _windowProcessIdentity(hwnd);
          if (hwnd == 0 ||
              !looksLikeCodexWindowIdentity(
                title: _windowTitle(hwnd),
                processName: identity.name,
                processPath: identity.path,
              )) {
            return TRUE;
          }

          if (!_isCurrentProcessWindow(hwnd)) {
            found.value = true;
            return FALSE;
          }

          return TRUE;
        },
        exceptionalReturn: FALSE,
      );

      try {
        EnumWindows(callback.nativeFunction, 0);
      } finally {
        callback.close();
      }

      return found.value;
    } finally {
      calloc.free(found);
    }
  }

  Future<bool> isWindowAlive(int hwnd) async {
    if (Platform.isMacOS) {
      return await boundsForWindow(hwnd) != null;
    }
    if (!Platform.isWindows) {
      return false;
    }
    return IsWindow(hwnd) != 0;
  }

  Future<bool> closeWindow(int hwnd) async {
    if (Platform.isMacOS) {
      final value = await _macosChannel.invokeMethod<Object?>(
        'closeWindow',
        {'window': hwnd},
      );
      return value == true;
    }
    if (!Platform.isWindows || IsWindow(hwnd) == 0) {
      return false;
    }
    return PostMessage(hwnd, WM_CLOSE, 0, 0) != 0;
  }

  Future<bool> terminateWindowProcess(int hwnd) async {
    if (Platform.isMacOS) {
      final value = await _macosChannel.invokeMethod<Object?>(
        'terminateWindowProcess',
        {'window': hwnd},
      );
      return value == true;
    }
    if (!Platform.isWindows || IsWindow(hwnd) == 0) {
      return false;
    }

    final windowProcessId = calloc<Uint32>();
    try {
      GetWindowThreadProcessId(hwnd, windowProcessId);
      final processId = windowProcessId.value;
      if (processId == 0 || processId == GetCurrentProcessId()) {
        return false;
      }
      final process = OpenProcess(PROCESS_TERMINATE, FALSE, processId);
      if (process == 0) {
        return false;
      }
      try {
        return TerminateProcess(process, 0) != 0;
      } finally {
        CloseHandle(process);
      }
    } finally {
      calloc.free(windowProcessId);
    }
  }

  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    if (Platform.isMacOS) {
      final value = await _macosChannel.invokeMethod<Object?>(
        'boundsForWindow',
        {'window': hwnd},
      );
      return WindowBounds.fromMap(value);
    }
    if (!Platform.isWindows) {
      return null;
    }
    return _boundsForWindowWindows(hwnd);
  }

  ToolbarPlacement placementForBounds(
    WindowBounds bounds, {
    required double toolbarHeight,
  }) {
    return ToolbarPlacement(
      left: bounds.right + ToolbarMetrics.sideGap,
      top: bounds.top + ToolbarMetrics.topOffset,
    );
  }

  Future<int?> findCurrentProcessWindow() async {
    if (Platform.isMacOS) {
      return _invokeMacInt('findCurrentProcessWindow');
    }
    if (!Platform.isWindows) {
      return null;
    }

    final processId = GetCurrentProcessId();
    final result = calloc<IntPtr>();
    try {
      final callback =
          NativeCallable<Uint32 Function(IntPtr, IntPtr)>.isolateLocal(
        (int hwnd, int lParam) {
          if (hwnd == 0) {
            return TRUE;
          }

          final windowProcessId = calloc<Uint32>();
          try {
            GetWindowThreadProcessId(hwnd, windowProcessId);
            if (windowProcessId.value == processId) {
              result.value = hwnd;
              return FALSE;
            }
          } finally {
            calloc.free(windowProcessId);
          }

          return TRUE;
        },
        exceptionalReturn: FALSE,
      );

      try {
        EnumWindows(callback.nativeFunction, 0);
      } finally {
        callback.close();
      }

      return result.value == 0 ? null : result.value;
    } finally {
      calloc.free(result);
    }
  }

  Future<void> moveWindow(
    int hwnd,
    ToolbarPlacement placement, {
    required int afterWindow,
  }) async {
    if (Platform.isMacOS) {
      await _macosChannel.invokeMethod<void>('moveWindow', {
        'window': hwnd,
        'left': placement.left,
        'top': placement.top,
      });
      return;
    }
    if (!Platform.isWindows) {
      return;
    }
    SetWindowPos(
      hwnd,
      afterWindow,
      placement.left.round(),
      placement.top.round(),
      0,
      0,
      _swpNoSize | _swpNoActivate,
    );
  }

  Future<void> hideWindow(int hwnd) async {
    if (Platform.isMacOS) {
      await _macosChannel.invokeMethod<void>('hideWindow', {'window': hwnd});
      return;
    }
    if (Platform.isWindows) {
      ShowWindow(hwnd, _swHide);
    }
  }

  Future<void> showWindow(int hwnd) async {
    if (Platform.isMacOS) {
      await _macosChannel.invokeMethod<void>('showWindow', {'window': hwnd});
      return;
    }
    if (Platform.isWindows) {
      ShowWindow(hwnd, _swShownoactivate);
    }
  }

  Future<bool> isUsableTargetWindow(int? hwnd) async {
    if (hwnd == null) {
      return false;
    }
    if (Platform.isMacOS) {
      final bounds = await boundsForWindow(hwnd);
      return bounds != null && hasMainWindowSize(bounds);
    }
    if (!Platform.isWindows ||
        IsWindowVisible(hwnd) == 0 ||
        IsIconic(hwnd) != 0) {
      return false;
    }
    final bounds = _boundsForWindowWindows(hwnd);
    return bounds != null && hasMainWindowSize(bounds);
  }

  bool hasMainWindowSize(WindowBounds bounds) {
    return bounds.left > -10000 &&
        bounds.top > -10000 &&
        bounds.width >= 420 &&
        bounds.height >= 320;
  }

  bool looksLikeCodexWindowTitle(String title) {
    return looksLikeCodexWindowIdentity(
      title: title,
      processName: '',
      processPath: '',
    );
  }

  bool looksLikeCodexWindowIdentity({
    required String title,
    required String processName,
    required String processPath,
  }) {
    final normalized = title.toLowerCase();
    if (normalized == 'followcodex' || normalized == 'follow_codex') {
      return false;
    }
    if (normalized.contains(' - google chrome') ||
        normalized.contains(' - microsoft edge') ||
        normalized.contains(' - firefox') ||
        normalized.contains(' - notepad++')) {
      return false;
    }

    if (normalized.contains('codex')) {
      return true;
    }

    final normalizedProcessName = processName.toLowerCase();
    final normalizedProcessPath = processPath.toLowerCase();
    final isCodexAppPackage = normalizedProcessPath.contains(
      r'\windowsapps\openai.codex_',
    );
    final isRenamedCodexProcess = normalizedProcessName == 'chatgpt.exe' ||
        normalizedProcessName == 'chatgpt' ||
        normalizedProcessName == 'codex.exe' ||
        normalizedProcessName == 'codex';
    return isCodexAppPackage && isRenamedCodexProcess;
  }

  WindowBounds? _boundsForWindowWindows(int hwnd) {
    final rect = calloc<RECT>();
    try {
      if (GetWindowRect(hwnd, rect) == 0) {
        return null;
      }

      return WindowBounds(
        left: rect.ref.left,
        top: rect.ref.top,
        right: rect.ref.right,
        bottom: rect.ref.bottom,
      );
    } finally {
      calloc.free(rect);
    }
  }

  String _windowTitle(int hwnd) {
    final length = GetWindowTextLength(hwnd);
    if (length <= 0) {
      return '';
    }

    final buffer = wsalloc(length + 1);
    try {
      GetWindowText(hwnd, buffer, length + 1);
      return buffer.toDartString();
    } finally {
      free(buffer);
    }
  }

  _WindowProcessIdentity _windowProcessIdentity(int hwnd) {
    if (hwnd == 0) {
      return const _WindowProcessIdentity(name: '', path: '');
    }

    final windowProcessId = calloc<Uint32>();
    try {
      GetWindowThreadProcessId(hwnd, windowProcessId);
      final processId = windowProcessId.value;
      if (processId == 0) {
        return const _WindowProcessIdentity(name: '', path: '');
      }

      final process = OpenProcess(
        PROCESS_QUERY_LIMITED_INFORMATION,
        FALSE,
        processId,
      );
      if (process == 0) {
        return const _WindowProcessIdentity(name: '', path: '');
      }

      try {
        final size = calloc<Uint32>()..value = MAX_PATH;
        final buffer = wsalloc(MAX_PATH);
        try {
          if (QueryFullProcessImageName(process, 0, buffer, size) == 0) {
            return const _WindowProcessIdentity(name: '', path: '');
          }
          final path = buffer.toDartString();
          return _WindowProcessIdentity(
            name: path.split(RegExp(r'[\\/]')).last,
            path: path,
          );
        } finally {
          calloc.free(size);
          free(buffer);
        }
      } finally {
        CloseHandle(process);
      }
    } finally {
      calloc.free(windowProcessId);
    }
  }

  bool _isCurrentProcessWindow(int hwnd) {
    final windowProcessId = calloc<Uint32>();
    try {
      GetWindowThreadProcessId(hwnd, windowProcessId);
      return windowProcessId.value == GetCurrentProcessId();
    } finally {
      calloc.free(windowProcessId);
    }
  }

  Future<int?> _invokeMacInt(String method) async {
    final value = await _macosChannel.invokeMethod<Object?>(method);
    return (value as num?)?.toInt();
  }

  Future<bool> _invokeMacBool(String method) async {
    final value = await _macosChannel.invokeMethod<Object?>(method);
    return value == true;
  }
}
