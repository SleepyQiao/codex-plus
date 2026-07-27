import 'package:flutter/material.dart';

import 'codex_theme.dart';

class ToolbarPalette {
  const ToolbarPalette({
    required this.shellTop,
    required this.shellBottom,
    required this.shellBorder,
    required this.shellShadow,
    required this.floatingShadow,
    required this.icon,
    required this.iconHover,
    required this.hoverFill,
    required this.selectedFill,
    required this.selectedIcon,
    required this.activeFill,
    required this.activeIcon,
    required this.tooltipFill,
    required this.tooltipText,
    required this.toastFill,
    required this.toastText,
  });

  final Color shellTop;
  final Color shellBottom;
  final Color shellBorder;
  final Color shellShadow;
  final Color floatingShadow;
  final Color icon;
  final Color iconHover;
  final Color hoverFill;
  final Color selectedFill;
  final Color selectedIcon;
  final Color activeFill;
  final Color activeIcon;
  final Color tooltipFill;
  final Color tooltipText;
  final Color toastFill;
  final Color toastText;

  static const light = ToolbarPalette(
    shellTop: Color(0xffffffff),
    shellBottom: Color(0xffffffff),
    shellBorder: Color(0x1a000000),
    shellShadow: Colors.transparent,
    floatingShadow: Color(0x1a000000),
    icon: Color(0xff111111),
    iconHover: Color(0xff111111),
    hoverFill: Color(0x0f000000),
    selectedFill: Color(0xff111111),
    selectedIcon: Color(0xffffffff),
    activeFill: Color(0xffe5bb5d),
    activeIcon: Color(0xff111111),
    tooltipFill: Color(0xffffffff),
    tooltipText: Color(0xff111111),
    toastFill: Color(0xffffffff),
    toastText: Color(0xff111111),
  );

  static const dark = ToolbarPalette(
    shellTop: Color(0xff202421),
    shellBottom: Color(0xff151816),
    shellBorder: Color(0x5ce5bb5d),
    shellShadow: Colors.transparent,
    floatingShadow: Color(0x66232320),
    icon: Color(0xffd8d0c1),
    iconHover: Color(0xfffff1c7),
    hoverFill: Color(0x1fe5bb5d),
    selectedFill: Color(0xffe5bb5d),
    selectedIcon: Color(0xff161713),
    activeFill: Color(0xff4fd1c5),
    activeIcon: Color(0xff071412),
    tooltipFill: Color(0xff151816),
    tooltipText: Color(0xfffff3d2),
    toastFill: Color(0xff151816),
    toastText: Color(0xfffff3d2),
  );

  static ToolbarPalette fromTheme(CodexThemeMode mode) {
    return mode == CodexThemeMode.dark ? dark : light;
  }
}
