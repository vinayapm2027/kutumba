import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Locate isolated, high-contrast printed rupee signs in a *redacted* JPEG.
/// A sign must have two distinct horizontal strokes, a curved shoulder, and a
/// single diagonal leg. A miss simply leaves the amount for manual review.
/// Return only the adjacent digit strips for a second, independent OCR pass.
List<Uint8List> rupeeStrips(Uint8List jpeg) {
  if (jpeg.length > 460000) return const [];
  final decoder = img.JpegDecoder();
  final info = decoder.startDecode(jpeg);
  if (info == null || info.width > 2200 || info.height > 2200) return const [];
  final image = decoder.decodeFrame(0);
  if (image == null) {
    return const [];
  }
  final width = image.width, height = image.height;
  final rgb = image.getBytes(order: img.ChannelOrder.rgb);
  final pixels = Uint8List(width * height);
  for (int p = 0; p < pixels.length; p++) {
    final i = p * 3;
    pixels[p] = ((rgb[i] * 3 + rgb[i + 1] * 6 + rgb[i + 2]) ~/ 10);
  }
  final strips = <Uint8List>[];
  int checks = 0;
  for (int y = 1; y < height - 17; y++) {
    int x = 0;
    final pos = y * width;
    while (x < width) {
      final left = x;
      final light = pixels[pos + x] >= 128;
      x++;
      while (x < width && (pixels[pos + x] >= 128) == light) {
        x++;
      }
      final w = x - left;
      if (left < 2 || w < 11 || w > 116 || x + w >= width) continue;
      if ((pixels[pos - width + left] >= 128) == light ||
          (pixels[pos - width + left + w ~/ 2] >= 128) == light ||
          (pixels[pos - width + x - 1] >= 128) == light) {
        continue;
      }
      if (++checks > 4000) return const [];
      final strip = _digits(image, pixels, left, y, w, light);
      if (strip != null) {
        strips.add(strip);
        // Too many values in one crop can be a table or a misidentification.
        if (strips.length > 4) return const [];
      }
    }
  }
  return strips;
}

Uint8List? _digits(
  img.Image image,
  Uint8List pixels,
  int x,
  int y,
  int w,
  bool light,
) {
  final width = image.width;
  bool ink(int i, int j) => (pixels[j * width + i] >= 128) == light;
  final contrast =
      (pixels[y * width + x + w ~/ 2] - pixels[(y - 1) * width + x + w ~/ 2])
          .abs();
  if (contrast < 90) return null;
  final rows = <({int first, int last, int count})>[];
  for (int j = y; j < math.min(y + w * 2 + 1, image.height); j++) {
    if (ink(x - 1, j) || ink(x + w, j)) return null;
    var first = w, last = -1, count = 0;
    for (int i = 0; i < w; i++) {
      if (ink(x + i, j)) {
        if (count == 0) first = i;
        last = i;
        count++;
      }
    }
    if (count == 0) break;
    rows.add((first: first, last: last, count: count));
  }
  final h = rows.length;
  if (h < 18 || h < w * 1.15 || h > w * 1.95 || y + h * 1.28 >= image.height) {
    return null;
  }
  bool bar(int j) => rows[j].count >= w * .88;
  int j = 0;
  while (j < h && bar(j)) {
    j++;
  }
  if (j > h * .18) return null;
  final gap = j;
  while (j < h && !bar(j)) {
    j++;
  }
  if (j - gap < 2 || j < h * .14 || j > h * .32) return null;
  final shoulder = rows[(gap + j) ~/ 2];
  if (shoulder.first < w * .18 ||
      shoulder.last < w * .45 ||
      shoulder.last > w * .94) {
    return null;
  }
  while (j < h && bar(j)) {
    j++;
  }
  if (j > h * .42) return null;
  if (!rows
      .sublist((h * .36).round(), (h * .60).round())
      .any((r) => r.first <= w * .1 && r.count >= w * .35)) {
    return null;
  }
  final start = rows[(h * .65).floor()];
  final end = rows[h - 2];
  if (start.first > w * .48 ||
      end.first - start.first < w * .21 ||
      end.last < w * .70) {
    return null;
  }
  for (final row in rows.skip((h * .64).ceil())) {
    if (row.count == 0 ||
        row.count > w * .55 ||
        row.last - row.first + 1 != row.count) {
      return null;
    }
  }
  // Require a clear gap at the left of the currency sign. Never crop
  // anything touching the glyph or manufacture a missing digit.
  if (x < h * .18) return null;
  final top = math.max(0, y - (h * .27).ceil()), bottom = y + (h * 1.24).ceil();
  bool filled(int i) {
    for (int j = top; j < bottom; j++) {
      if (ink(i, j)) return true;
    }
    return false;
  }

  for (int i = x - (h * .18).floor(); i < x; i++) {
    if (filled(i)) return null;
  }
  final begin = x + w;
  int first = begin;
  while (first < width && !filled(first)) {
    first++;
  }
  if (first == begin || first - begin > h * .48) return null;
  int last = first;
  for (int i = first; i < width && i - last < h * .55; i++) {
    if (filled(i)) last = i;
  }
  if (last - first < h * 1.25 || last - first > h * 15 || last >= width - 1) {
    return null;
  }
  final right = math.min(width, last + (h * .15).ceil());
  final result = img.copyCrop(
    image,
    x: begin,
    y: top,
    width: right - begin,
    height: bottom - top,
  );
  final bytes = img.encodeJpg(result, quality: 96);
  return bytes.length <= 460000 ? bytes : null;
}
