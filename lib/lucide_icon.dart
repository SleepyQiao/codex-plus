import 'package:flutter/widgets.dart';

class LucideIcon extends StatelessWidget {
  const LucideIcon({
    required this.paths,
    super.key,
    this.size = 21,
    this.strokeWidth = 2,
  });

  final List<LucidePath> paths;
  final double size;
  final double strokeWidth;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size.square(size),
      painter: _LucideIconPainter(
        color: IconTheme.of(context).color ?? const Color(0xff453d33),
        paths: paths,
        strokeWidth: strokeWidth,
      ),
    );
  }
}

class LucidePath {
  const LucidePath.line(this.points) : oval = null;
  const LucidePath.oval(this.oval) : points = const [];

  final List<Offset> points;
  final Rect? oval;
}

class LucideIcons {
  static const paintbrush = [
    LucidePath.line([
      Offset(14.8, 4.2),
      Offset(19.8, 9.2),
      Offset(10.1, 18.9),
      Offset(5.1, 18.9),
      Offset(5.1, 13.9),
      Offset(14.8, 4.2),
    ]),
    LucidePath.line([Offset(13, 6), Offset(18, 11)]),
    LucidePath.line([Offset(4, 21), Offset(10, 21)]),
  ];

  static const pawPrint = [
    LucidePath.oval(Rect.fromLTWH(8, 12, 8, 7)),
    LucidePath.oval(Rect.fromLTWH(3.5, 7.5, 4, 4.5)),
    LucidePath.oval(Rect.fromLTWH(9.8, 3, 4.4, 5)),
    LucidePath.oval(Rect.fromLTWH(16.5, 7.5, 4, 4.5)),
  ];

  static const testTube = [
    LucidePath.line([Offset(10, 2), Offset(14, 2)]),
    LucidePath.line([
      Offset(11, 2),
      Offset(11, 15),
      Offset(7.5, 20.5),
      Offset(16.5, 20.5),
      Offset(13, 15),
      Offset(13, 2),
    ]),
    LucidePath.line([Offset(9.2, 14), Offset(14.8, 14)]),
  ];

  static const user = [
    LucidePath.line([
      Offset(5, 21),
      Offset(5, 19),
      Offset(9, 15),
      Offset(15, 15),
      Offset(19, 19),
      Offset(19, 21)
    ]),
    LucidePath.oval(Rect.fromLTWH(8, 3, 8, 8)),
  ];

  static const building2 = [
    LucidePath.line([
      Offset(6, 22),
      Offset(6, 4),
      Offset(8, 2),
      Offset(16, 2),
      Offset(18, 4),
      Offset(18, 22)
    ]),
    LucidePath.line(
        [Offset(6, 12), Offset(4, 12), Offset(2, 14), Offset(2, 22)]),
    LucidePath.line(
        [Offset(18, 9), Offset(20, 9), Offset(22, 11), Offset(22, 22)]),
    LucidePath.line([Offset(10, 6), Offset(14, 6)]),
    LucidePath.line([Offset(10, 10), Offset(14, 10)]),
    LucidePath.line([Offset(10, 14), Offset(14, 14)]),
    LucidePath.line([Offset(10, 18), Offset(14, 18)]),
  ];

  static const globe = [
    LucidePath.oval(Rect.fromLTWH(2, 2, 20, 20)),
    LucidePath.line([Offset(2, 12), Offset(22, 12)]),
    LucidePath.line(
        [Offset(12, 2), Offset(15, 7), Offset(15, 17), Offset(12, 22)]),
    LucidePath.line(
        [Offset(12, 2), Offset(9, 7), Offset(9, 17), Offset(12, 22)]),
  ];

  static const fileText = [
    LucidePath.line([
      Offset(14, 2),
      Offset(6, 2),
      Offset(4, 4),
      Offset(4, 20),
      Offset(6, 22),
      Offset(18, 22),
      Offset(20, 20),
      Offset(20, 8),
      Offset(14, 2),
    ]),
    LucidePath.line([Offset(14, 2), Offset(14, 8), Offset(20, 8)]),
    LucidePath.line([Offset(8, 13), Offset(16, 13)]),
    LucidePath.line([Offset(8, 17), Offset(16, 17)]),
    LucidePath.line([Offset(8, 9), Offset(10, 9)]),
  ];

  static const refreshCw = [
    LucidePath.line([
      Offset(21, 12),
      Offset(21, 7),
      Offset(16, 7),
    ]),
    LucidePath.line([
      Offset(3, 12),
      Offset(3, 17),
      Offset(8, 17),
    ]),
    LucidePath.line([
      Offset(18.4, 5.6),
      Offset(16, 7),
      Offset(18.4, 9.4),
    ]),
    LucidePath.line([
      Offset(5.6, 14.6),
      Offset(8, 17),
      Offset(5.6, 19.4),
    ]),
    LucidePath.line([
      Offset(20, 7),
      Offset(18.7, 5.7),
      Offset(16.9, 4.7),
      Offset(14.8, 4.1),
      Offset(12.5, 4),
      Offset(8.1, 4.8),
      Offset(5, 7.9),
    ]),
    LucidePath.line([
      Offset(4, 17),
      Offset(5.3, 18.3),
      Offset(7.1, 19.3),
      Offset(9.2, 19.9),
      Offset(11.5, 20),
      Offset(15.9, 19.2),
      Offset(19, 16.1),
    ]),
  ];

  static const deepSeek = [
    LucidePath.line([
      Offset(4, 13),
      Offset(6, 8),
      Offset(10, 5),
      Offset(15, 6),
      Offset(19, 10),
      Offset(20, 14),
      Offset(17, 18),
      Offset(11, 19),
      Offset(6, 17),
      Offset(4, 13),
    ]),
    LucidePath.line([
      Offset(9, 13),
      Offset(12, 10),
      Offset(16, 11),
      Offset(18, 14),
    ]),
    LucidePath.oval(Rect.fromLTWH(13.5, 10, 2.5, 2.5)),
    LucidePath.line([Offset(5, 16), Offset(2, 19)]),
  ];

  static const glm = [
    LucidePath.oval(Rect.fromLTWH(3, 3, 18, 18)),
    LucidePath.line([
      Offset(8, 8),
      Offset(12, 6),
      Offset(16, 8),
      Offset(17, 12),
      Offset(15, 16),
      Offset(11, 18),
      Offset(7, 16),
      Offset(6, 12),
      Offset(8, 8),
    ]),
    LucidePath.line([Offset(9, 12), Offset(15, 12)]),
    LucidePath.line([Offset(12, 9), Offset(12, 15)]),
    LucidePath.line([Offset(16, 17), Offset(19, 20)]),
  ];

  static const qwen = [
    LucidePath.line([
      Offset(12, 3),
      Offset(19, 7),
      Offset(19, 15),
      Offset(12, 21),
      Offset(5, 15),
      Offset(5, 7),
      Offset(12, 3),
    ]),
    LucidePath.line([Offset(8, 9), Offset(12, 7), Offset(16, 9)]),
    LucidePath.line([Offset(8, 15), Offset(12, 17), Offset(16, 15)]),
    LucidePath.line([Offset(8, 9), Offset(8, 15)]),
    LucidePath.line([Offset(16, 9), Offset(16, 15)]),
    LucidePath.line([Offset(12, 7), Offset(12, 17)]),
  ];

  static const x = [
    LucidePath.line([Offset(18, 6), Offset(6, 18)]),
    LucidePath.line([Offset(6, 6), Offset(18, 18)]),
  ];
}

class _LucideIconPainter extends CustomPainter {
  const _LucideIconPainter({
    required this.color,
    required this.paths,
    required this.strokeWidth,
  });

  final Color color;
  final List<LucidePath> paths;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth * scale
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final iconPath in paths) {
      final oval = iconPath.oval;
      if (oval != null) {
        canvas.drawOval(_scaleRect(oval, scale), paint);
        continue;
      }

      final path = Path();
      for (var i = 0; i < iconPath.points.length; i++) {
        final point = iconPath.points[i] * scale;
        if (i == 0) {
          path.moveTo(point.dx, point.dy);
        } else {
          path.lineTo(point.dx, point.dy);
        }
      }
      canvas.drawPath(path, paint);
    }
  }

  Rect _scaleRect(Rect rect, double scale) {
    return Rect.fromLTRB(
      rect.left * scale,
      rect.top * scale,
      rect.right * scale,
      rect.bottom * scale,
    );
  }

  @override
  bool shouldRepaint(_LucideIconPainter oldDelegate) {
    return color != oldDelegate.color ||
        paths != oldDelegate.paths ||
        strokeWidth != oldDelegate.strokeWidth;
  }
}
