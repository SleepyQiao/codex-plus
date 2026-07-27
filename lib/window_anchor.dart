import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:flutter/services.dart';

import 'toolbar_metrics.dart';

const int _true = 1;
const int _false = 0;
const int _wmClose = 0x0010;
const int _processTerminate = 0x0001;

final DynamicLibrary _user32 = DynamicLibrary.open('user32.dll');
final DynamicLibrary _kernel32 = DynamicLibrary.open('kernel32.dll');

base class _Rect extends Struct {
  @Int32()
  external int left;

  @Int32()
  external int top;

  @Int32()
  external int right;

  @Int32()
  external int bottom;
}

final int Function(Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>, int)
    _enumWindows = _user32.lookupFunction<
        Int32 Function(
          Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>,
          IntPtr,
        ),
        int Function(
          Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>,
          int,
        )>('EnumWindows');
final int Function(int) _isWindowVisible =
    _user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
  'IsWindowVisible',
);
final int Function(int) _isIconic =
    _user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
  'IsIconic',
);
final int Function(int) _isWindow =
    _user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
  'IsWindow',
);
final int Function(int, int, int, int) _postMessage = _user32.lookupFunction<
    Int32 Function(IntPtr, Uint32, IntPtr, IntPtr),
    int Function(int, int, int, int)>('PostMessageW');
final int Function(int, Pointer<Uint32>) _getWindowThreadProcessId =
    _user32.lookupFunction<Uint32 Function(IntPtr, Pointer<Uint32>),
        int Function(int, Pointer<Uint32>)>('GetWindowThreadProcessId');
final int Function(int, Pointer<_Rect>) _getWindowRect = _user32.lookupFunction<
    Int32 Function(IntPtr, Pointer<_Rect>),
    int Function(int, Pointer<_Rect>)>('GetWindowRect');
final int Function(int) _getWindowTextLength =
    _user32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
  'GetWindowTextLengthW',
);
final int Function(int, Pointer<Utf16>, int) _getWindowText =
    _user32.lookupFunction<Int32 Function(IntPtr, Pointer<Utf16>, Int32),
        int Function(int, Pointer<Utf16>, int)>('GetWindowTextW');
final int Function(int, int, int, int, int, int, int) _setWindowPos =
    _user32.lookupFunction<
        Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
        int Function(int, int, int, int, int, int, int)>('SetWindowPos');
final int Function(int, int) _showWindow = _user32
    .lookupFunction<Int32 Function(IntPtr, Int32), int Function(int, int)>(
  'ShowWindow',
);
final int Function() _getCurrentProcessId =
    _kernel32.lookupFunction<Uint32 Function(), int Function()>(
  'GetCurrentProcessId',
);
final int Function(int, int, int) _openProcess = _kernel32.lookupFunction<
    IntPtr Function(Uint32, Int32, Uint32),
    int Function(int, int, int)>('OpenProcess');
final int Function(int, int) _terminateProcess = _kernel32.lookupFunction<
    Int32 Function(IntPtr, Uint32), int Function(int, int)>('TerminateProcess');
final int Function(int) _closeHandle =
    _kernel32.lookupFunction<Int32 Function(IntPtr), int Function(int)>(
  'CloseHandle',
);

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
          NativeCallable<Int32 Function(IntPtr, IntPtr)>.isolateLocal(
        (int hwnd, int lParam) {
          if (hwnd == 0 ||
              _isWindowVisible(hwnd) == 0 ||
              _isIconic(hwnd) != 0) {
            return _true;
          }

          final bounds = _boundsForWindowWindows(hwnd);
          final title = _windowTitle(hwnd);
          if (looksLikeCodexWindowTitle(title) &&
              bounds != null &&
              hasMainWindowSize(bounds) &&
              !_isCurrentProcessWindow(hwnd)) {
            result.value = hwnd;
            return _false;
          }

          return _true;
        },
        exceptionalReturn: _false,
      );

      try {
        _enumWindows(callback.nativeFunction, 0);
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
          NativeCallable<Int32 Function(IntPtr, IntPtr)>.isolateLocal(
        (int hwnd, int lParam) {
          if (hwnd == 0 || !looksLikeCodexWindowTitle(_windowTitle(hwnd))) {
            return _true;
          }

          if (!_isCurrentProcessWindow(hwnd)) {
            found.value = true;
            return _false;
          }

          return _true;
        },
        exceptionalReturn: _false,
      );

      try {
        _enumWindows(callback.nativeFunction, 0);
      } finally {
        callback.close();
      }

      return found.value;
    } finally {
      calloc.free(found);
    }
  }

  Future<bool> hasAnyCodexProcess() async {
    if (Platform.isMacOS) {
      return _invokeMacBool('hasAnyCodexProcess');
    }
    return hasAnyCodexWindow();
  }

  Future<bool> hasMacosScreenCaptureAccess() async {
    if (!Platform.isMacOS) {
      return true;
    }
    return _invokeMacBool('hasScreenCaptureAccess');
  }

  Future<bool> requestMacosScreenCaptureAccess() async {
    if (!Platform.isMacOS) {
      return true;
    }
    return _invokeMacBool('requestScreenCaptureAccess');
  }

  Future<void> openMacosScreenCaptureSettings() async {
    if (!Platform.isMacOS) {
      return;
    }
    await _invokeMacMethod<void>('openScreenCaptureSettings');
  }

  Future<bool> isWindowAlive(int hwnd) async {
    if (Platform.isMacOS) {
      return await boundsForWindow(hwnd) != null;
    }
    if (!Platform.isWindows) {
      return false;
    }
    return _isWindow(hwnd) != 0;
  }

  Future<bool> closeWindow(int hwnd) async {
    if (Platform.isMacOS) {
      final value = await _invokeMacMethod<Object?>(
        'closeWindow',
        {'window': hwnd},
      );
      return value == true;
    }
    if (!Platform.isWindows || _isWindow(hwnd) == 0) {
      return false;
    }
    return _postMessage(hwnd, _wmClose, 0, 0) != 0;
  }

  Future<bool> terminateWindowProcess(int hwnd) async {
    if (Platform.isMacOS) {
      final value = await _invokeMacMethod<Object?>(
        'terminateWindowProcess',
        {'window': hwnd},
      );
      return value == true;
    }
    if (!Platform.isWindows || _isWindow(hwnd) == 0) {
      return false;
    }

    final windowProcessId = calloc<Uint32>();
    try {
      _getWindowThreadProcessId(hwnd, windowProcessId);
      final processId = windowProcessId.value;
      if (processId == 0 || processId == _getCurrentProcessId()) {
        return false;
      }
      final process = _openProcess(_processTerminate, _false, processId);
      if (process == 0) {
        return false;
      }
      try {
        return _terminateProcess(process, 0) != 0;
      } finally {
        _closeHandle(process);
      }
    } finally {
      calloc.free(windowProcessId);
    }
  }

  Future<bool> terminateChatGPTProcess() async {
    if (Platform.isMacOS) {
      return _invokeMacBool('terminateChatGPTProcess');
    }
    return false;
  }

  Future<bool> forceTerminateChatGPTProcess() async {
    if (Platform.isMacOS) {
      return _invokeMacBool('forceTerminateChatGPTProcess');
    }
    return false;
  }

  Future<WindowBounds?> boundsForWindow(int hwnd) async {
    if (Platform.isMacOS) {
      final value = await _invokeMacMethod<Object?>(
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

    final processId = _getCurrentProcessId();
    final result = calloc<IntPtr>();
    try {
      final callback =
          NativeCallable<Int32 Function(IntPtr, IntPtr)>.isolateLocal(
        (int hwnd, int lParam) {
          if (hwnd == 0) {
            return _true;
          }

          final windowProcessId = calloc<Uint32>();
          try {
            _getWindowThreadProcessId(hwnd, windowProcessId);
            if (windowProcessId.value == processId) {
              result.value = hwnd;
              return _false;
            }
          } finally {
            calloc.free(windowProcessId);
          }

          return _true;
        },
        exceptionalReturn: _false,
      );

      try {
        _enumWindows(callback.nativeFunction, 0);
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
      await _invokeMacMethod<void>('moveWindow', {
        'window': hwnd,
        'left': placement.left,
        'top': placement.top,
      });
      return;
    }
    if (!Platform.isWindows) {
      return;
    }
    _setWindowPos(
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
      await _invokeMacMethod<void>('hideWindow', {'window': hwnd});
      return;
    }
    if (Platform.isWindows) {
      _showWindow(hwnd, _swHide);
    }
  }

  Future<void> hideToStatusItem(int hwnd) async {
    if (Platform.isMacOS) {
      await _invokeMacMethod<void>('hideToStatusItem', {'window': hwnd});
      return;
    }
    await hideWindow(hwnd);
  }

  Future<void> showWindow(int hwnd) async {
    if (Platform.isMacOS) {
      await _invokeMacMethod<void>('showWindow', {'window': hwnd});
      return;
    }
    if (Platform.isWindows) {
      _showWindow(hwnd, _swShownoactivate);
    }
  }

  Future<void> updateStatusItemMenu({
    required bool showModelActions,
    required List<Map<String, String>> skinPackages,
    required String? selectedSkinId,
    required bool chatSkinApplied,
  }) async {
    if (!Platform.isMacOS) {
      return;
    }
    await _invokeMacMethod<void>('updateStatusItemMenu', {
      'showModelActions': showModelActions,
      'skinPackages': skinPackages,
      'selectedSkinId': selectedSkinId,
      'chatSkinApplied': chatSkinApplied,
    });
  }

  void setShowToolbarFromStatusItemHandler(
    FutureOr<void> Function()? handler,
  ) {
    setStatusItemMenuActionHandler(handler == null
        ? null
        : (action) async {
            if (action == 'showToolbar') {
              await handler();
            }
          });
  }

  void setStatusItemMenuActionHandler(
    FutureOr<void> Function(String action)? handler,
  ) {
    if (!Platform.isMacOS) {
      return;
    }
    _macosChannel.setMethodCallHandler(handler == null
        ? null
        : (call) async {
            if (call.method == 'showToolbarFromStatusItem') {
              await handler('showToolbar');
              return null;
            }
            if (call.method == 'statusItemMenuAction') {
              final arguments = call.arguments;
              final action = arguments is String
                  ? arguments
                  : arguments is Map
                      ? arguments['action'] as String?
                      : null;
              if (action != null) {
                await handler(action);
              }
              return null;
            }
            throw MissingPluginException('No handler for ${call.method}');
          });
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
        _isWindowVisible(hwnd) == 0 ||
        _isIconic(hwnd) != 0) {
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
    return looksLikeChatGPTWindowTitle(title);
  }

  bool looksLikeChatGPTWindowTitle(String title) {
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

    return normalized.contains('chatgpt');
  }

  WindowBounds? _boundsForWindowWindows(int hwnd) {
    final rect = calloc<_Rect>();
    try {
      if (_getWindowRect(hwnd, rect) == 0) {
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
    final length = _getWindowTextLength(hwnd);
    if (length <= 0) {
      return '';
    }

    final buffer = calloc<Uint16>(length + 1).cast<Utf16>();
    try {
      _getWindowText(hwnd, buffer, length + 1);
      return buffer.toDartString();
    } finally {
      calloc.free(buffer);
    }
  }

  bool _isCurrentProcessWindow(int hwnd) {
    final windowProcessId = calloc<Uint32>();
    try {
      _getWindowThreadProcessId(hwnd, windowProcessId);
      return windowProcessId.value == _getCurrentProcessId();
    } finally {
      calloc.free(windowProcessId);
    }
  }

  Future<int?> _invokeMacInt(String method) async {
    final value = await _invokeMacMethod<Object?>(method);
    return (value as num?)?.toInt();
  }

  Future<bool> _invokeMacBool(String method) async {
    final value = await _invokeMacMethod<Object?>(method);
    return value == true;
  }

  Future<T?> _invokeMacMethod<T>(String method, [Object? arguments]) async {
    try {
      return await _macosChannel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }
}
