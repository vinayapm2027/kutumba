import 'dart:typed_data';

import 'package:image/image.dart' as img;

// Synthetic, scalable printed mark with two crossbars, a bowl and a leg.
// No font or screenshot assets from a host device enter this fixture.
Uint8List printedRupee({bool dark = true, bool omitBar = false}) {
  final page = img.Image(width: 660, height: 360);
  final ink = dark ? img.ColorRgb8(247, 250, 249) : img.ColorRgb8(15, 24, 29);
  img.fill(
    page,
    color: dark ? img.ColorRgb8(15, 24, 29) : img.ColorRgb8(247, 250, 249),
  );
  img.drawString(
    page,
    'Home Loan',
    font: img.arial48,
    x: 80,
    y: 25,
    color: ink,
  );
  img.drawString(
    page,
    'Principal outstanding',
    font: img.arial48,
    x: 80,
    y: 114,
    color: ink,
  );
  const x = 80, y = 226;
  void stroke(int i, int j, int length, int h) => img.fillRect(
    page,
    x1: x + i,
    y1: y + j,
    x2: x + i + length - 1,
    y2: y + j + h - 1,
    color: ink,
  );
  stroke(0, 0, 24, 4);
  if (!omitBar) stroke(0, 8, 24, 4);
  stroke(10, 4, 7, 3);
  stroke(12, 7, 7, 7);
  stroke(10, 14, 7, 2);
  stroke(0, 16, 15, 3);
  for (int j = 19; j < 36; j++) {
    stroke(1 + (j - 19) * 15 ~/ 16, j, 7, 1);
  }
  img.drawString(
    page,
    '14,59,150',
    font: img.arial48,
    x: 110,
    y: 218,
    color: ink,
  );
  return img.encodePng(page);
}
