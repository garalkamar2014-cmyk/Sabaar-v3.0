import 'dart:ui';

/// The Sabaar cactus, drawn on a 24 x 24 grid. The three dots are real holes.
Path buildCactusPath() {
  final p = Path()..fillType = PathFillType.evenOdd;
  p.moveTo(21.5,10);
  p.cubicTo(20.119,10,19,11.119,19,12.5);
  p.lineTo(19,14);
  p.cubicTo(19,14.552,18.552,15,18,15);
  p.cubicTo(17.448,15,17,14.552,17,14);
  p.lineTo(17,5);
  p.cubicTo(17,2.078,14.48,-0.266,11.5,0.024);
  p.cubicTo(8.903,0.278,7,2.613,7,5.223);
  p.lineTo(7,9);
  p.cubicTo(7,9.552,6.552,10,6,10);
  p.cubicTo(5.448,10,5,9.552,5,9);
  p.lineTo(5,7.5);
  p.cubicTo(5,6.119,3.881,5,2.5,5);
  p.cubicTo(1.119,5,0,6.119,0,7.5);
  p.lineTo(0,10);
  p.cubicTo(0,12.761,2.239,15,5,15);
  p.lineTo(7,15);
  p.lineTo(7,20);
  p.cubicTo(7,22.209,8.791,24,11,24);
  p.lineTo(13,24);
  p.cubicTo(15.209,24,17,22.209,17,20);
  p.lineTo(19,20);
  p.cubicTo(21.761,20,24,17.761,24,15);
  p.lineTo(24,12.5);
  p.cubicTo(24,11.119,22.881,10,21.5,10);
  p.close();
  p.moveTo(10.5,20);
  p.cubicTo(9.672,20,9,19.328,9,18.5);
  p.cubicTo(9,17.672,9.672,17,10.5,17);
  p.cubicTo(11.328,17,12,17.672,12,18.5);
  p.cubicTo(12,19.328,11.328,20,10.5,20);
  p.close();
  p.moveTo(10.5,8);
  p.cubicTo(9.672,8,9,7.328,9,6.5);
  p.cubicTo(9,5.672,9.672,5,10.5,5);
  p.cubicTo(11.328,5,12,5.672,12,6.5);
  p.cubicTo(12,7.328,11.328,8,10.5,8);
  p.close();
  p.moveTo(13.5,14);
  p.cubicTo(12.672,14,12,13.328,12,12.5);
  p.cubicTo(12,11.672,12.672,11,13.5,11);
  p.cubicTo(14.328,11,15,11.672,15,12.5);
  p.cubicTo(15,13.328,14.328,14,13.5,14);
  p.close();
  return p;
}

final Path kCactus = buildCactusPath();
