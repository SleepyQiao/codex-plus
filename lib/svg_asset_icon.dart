import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

class SvgAssetIcon extends StatelessWidget {
  const SvgAssetIcon({
    required this.assetPath,
    super.key,
    this.size = 21,
  });

  final String assetPath;
  final double size;

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<String>(
      future: rootBundle.loadString(assetPath),
      builder: (context, snapshot) {
        final svg = snapshot.data;
        if (svg == null) {
          return SizedBox.square(dimension: size);
        }

        return CustomPaint(
          size: Size.square(size),
          painter: _SvgAssetIconPainter(
            color: IconTheme.of(context).color ?? const Color(0xff453d33),
            path: SvgPathParser.parse(_extractPathData(svg)),
            stroke: isStrokeSvg(svg),
            strokeWidth: strokeWidth(svg),
          ),
        );
      },
    );
  }

  static bool isStrokeSvg(String svg) {
    return RegExp(r'stroke="(?:currentColor|#[0-9a-fA-F]{3,8})"').hasMatch(svg);
  }

  static double strokeWidth(String svg) {
    final match = RegExp(r'stroke-width="([^"]+)"').firstMatch(svg);
    if (match == null) {
      return 2;
    }
    return double.tryParse(match.group(1)!) ?? 2;
  }

  String _extractPathData(String svg) {
    final pathData = RegExp(r'<path[^>]*\sd="([^"]+)"')
        .allMatches(svg)
        .map((match) => match.group(1)!)
        .join(' ');
    final polygonData = RegExp(r'<polygon[^>]*\spoints="([^"]+)"')
        .allMatches(svg)
        .map((match) => SvgPathParser.polygonPointsToPathData(match.group(1)!))
        .join(' ');
    return '$pathData $polygonData'.trim();
  }
}

class SvgPathParser {
  SvgPathParser._(this.tokens);

  final List<String> tokens;
  var index = 0;
  var command = '';
  var current = Offset.zero;
  var subpathStart = Offset.zero;
  var lastCubicControl = Offset.zero;
  var hasLastCubicControl = false;
  final path = Path();

  static Path parse(String pathData) {
    if (pathData.trim().isEmpty) {
      return Path();
    }
    return SvgPathParser._(_tokenize(pathData))._parse();
  }

  static String polygonPointsToPathData(String points) {
    final tokens = RegExp(
      r'[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
    ).allMatches(points).map((match) => match.group(0)!).toList();
    if (tokens.length < 4) {
      return '';
    }

    final buffer = StringBuffer('M${tokens[0]} ${tokens[1]}');
    for (var index = 2; index + 1 < tokens.length; index += 2) {
      buffer.write(' L${tokens[index]} ${tokens[index + 1]}');
    }
    buffer.write(' Z');
    return buffer.toString();
  }

  static Path parsePolygonPoints(String points) {
    return parse(polygonPointsToPathData(points));
  }

  static List<String> _tokenize(String data) {
    return RegExp(
      r'[AaCcHhLlMmQqSsVvZz]|[-+]?(?:\d*\.\d+|\d+\.?)(?:[eE][-+]?\d+)?',
    ).allMatches(data).map((match) => match.group(0)!).toList();
  }

  Path _parse() {
    while (index < tokens.length) {
      if (_isCommand(tokens[index])) {
        command = tokens[index++];
      }
      if (command.isEmpty) {
        break;
      }
      _runCommand(command);
    }
    return path;
  }

  void _runCommand(String rawCommand) {
    final relative = rawCommand == rawCommand.toLowerCase();
    switch (rawCommand.toUpperCase()) {
      case 'M':
        _moveTo(relative);
        break;
      case 'L':
        while (_hasNumber()) {
          _lineTo(_readPoint(relative));
        }
        break;
      case 'H':
        while (_hasNumber()) {
          final x = _readNumber();
          final next = Offset(relative ? current.dx + x : x, current.dy);
          path.lineTo(next.dx, next.dy);
          current = next;
        }
        break;
      case 'V':
        while (_hasNumber()) {
          final y = _readNumber();
          final next = Offset(current.dx, relative ? current.dy + y : y);
          path.lineTo(next.dx, next.dy);
          current = next;
        }
        break;
      case 'C':
        while (_hasNumber()) {
          final c1 = _readPoint(relative);
          final c2 = _readPoint(relative);
          final end = _readPoint(relative);
          path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
          current = end;
          lastCubicControl = c2;
          hasLastCubicControl = true;
        }
        break;
      case 'S':
        while (_hasNumber()) {
          final c1 = hasLastCubicControl
              ? Offset(
                  current.dx * 2 - lastCubicControl.dx,
                  current.dy * 2 - lastCubicControl.dy,
                )
              : current;
          final c2 = _readPoint(relative);
          final end = _readPoint(relative);
          path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
          current = end;
          lastCubicControl = c2;
          hasLastCubicControl = true;
        }
        break;
      case 'Q':
        while (_hasNumber()) {
          final c = _readPoint(relative);
          final end = _readPoint(relative);
          path.quadraticBezierTo(c.dx, c.dy, end.dx, end.dy);
          current = end;
          hasLastCubicControl = false;
        }
        break;
      case 'A':
        while (_hasNumber() && _numberRunLength() >= 7) {
          _readNumber();
          _readNumber();
          _readNumber();
          _readNumber();
          _readNumber();
          final end = _readPoint(relative);
          path.lineTo(end.dx, end.dy);
          current = end;
        }
        while (_hasNumber()) {
          index++;
        }
        hasLastCubicControl = false;
        break;
      case 'Z':
        path.close();
        current = subpathStart;
        hasLastCubicControl = false;
        break;
      default:
        index++;
    }
  }

  void _moveTo(bool relative) {
    if (!_hasNumber()) {
      return;
    }
    final first = _readPoint(relative);
    path.moveTo(first.dx, first.dy);
    current = first;
    subpathStart = first;
    hasLastCubicControl = false;
    while (_hasNumber()) {
      _lineTo(_readPoint(relative));
    }
  }

  void _lineTo(Offset point) {
    path.lineTo(point.dx, point.dy);
    current = point;
    hasLastCubicControl = false;
  }

  Offset _readPoint(bool relative) {
    final x = _readNumber();
    final y = _readNumber();
    final point = Offset(x, y);
    return relative ? current + point : point;
  }

  double _readNumber() => double.parse(tokens[index++]);

  bool _hasNumber() {
    return index < tokens.length && !_isCommand(tokens[index]);
  }

  int _numberRunLength() {
    var count = 0;
    var cursor = index;
    while (cursor < tokens.length && !_isCommand(tokens[cursor])) {
      count++;
      cursor++;
    }
    return count;
  }

  bool _isCommand(String token) => RegExp(r'^[A-Za-z]$').hasMatch(token);
}

class _SvgAssetIconPainter extends CustomPainter {
  const _SvgAssetIconPainter({
    required this.color,
    required this.path,
    required this.stroke,
    required this.strokeWidth,
  });

  final Color color;
  final Path path;
  final bool stroke;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = path.getBounds();
    if (bounds.isEmpty) {
      return;
    }

    final scale = size.width / math.max(bounds.width, bounds.height);
    final fittedPath = path.transform(
      (Matrix4.identity()
            ..translateByDouble(
              (size.width - bounds.width * scale) / 2 - bounds.left * scale,
              (size.height - bounds.height * scale) / 2 - bounds.top * scale,
              0,
              1,
            )
            ..scaleByDouble(scale, scale, 1, 1))
          .storage,
    );
    final paint = Paint()
      ..color = color
      ..style = stroke ? PaintingStyle.stroke : PaintingStyle.fill
      ..strokeWidth = strokeWidth * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(fittedPath, paint);
  }

  @override
  bool shouldRepaint(_SvgAssetIconPainter oldDelegate) {
    return color != oldDelegate.color ||
        path != oldDelegate.path ||
        stroke != oldDelegate.stroke ||
        strokeWidth != oldDelegate.strokeWidth;
  }
}
