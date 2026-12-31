import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:image/image.dart' as img;

const maxImageBytes = 460000;
final _hash = RegExp(r'^[0-9a-f]{64}$');
String imageDigest(Uint8List bytes) => sha256.convert(bytes).toString();

/// Immutable import history prevents a second copy even after editing or
/// archiving. Only an explicitly retained, re-encoded image is stored.
final class Filing {
  Filing(Iterable<String> ids, {Uint8List? image})
    : sources = List.unmodifiable(ids.toSet().toList()..sort()),
      jpeg = image == null
          ? null
          : Uint8List.fromList(image).asUnmodifiableView() {
    if (sources.isEmpty ||
        sources.length > 64 ||
        sources.any((v) => !_hash.hasMatch(v))) {
      throw const FormatException();
    }
    if (image != null) {
      if (image.length < 4 ||
          image.length > maxImageBytes ||
          image[0] != 255 ||
          image[1] != 216 ||
          image[image.length - 2] != 255 ||
          image.last != 217) {
        throw const FormatException();
      }
      final info = img.JpegDecoder().startDecode(image);
      if (info == null ||
          info.width < 1 ||
          info.height < 1 ||
          info.width > 2200 ||
          info.height > 2200) {
        throw const FormatException();
      }
    }
  }
  final List<String> sources;
  final Uint8List? jpeg;
  late final Map<String, Object> json = Map.unmodifiable({
    'sources': sources,
    if (jpeg != null) ...{
      'jpeg': base64Encode(jpeg!),
      'sha256': imageDigest(jpeg!),
    },
  });

  factory Filing.decode(Object? data) {
    if (data is! Map<String, dynamic> || data['sources'] is! List) {
      throw const FormatException();
    }
    final ids = data['sources'] as List;
    if (ids.length > 64 ||
        ids.any((v) => v is! String) ||
        ids.toSet().length != ids.length) {
      throw const FormatException();
    }
    Uint8List? bytes;
    if (data.length != 1) {
      final encoded = data['jpeg'];
      if (data.length != 3 || encoded is! String || encoded.length > 613336) {
        throw const FormatException();
      }
      bytes = base64Decode(encoded);
      if (imageDigest(bytes) != data['sha256']) throw const FormatException();
    }
    return Filing(ids.cast<String>(), image: bytes);
  }
}

/// Normalized coordinates. Cropped pixels are discarded before any scaling.
/// Draw masks onto a fresh RGB buffer so no EXIF, thumbnails or transparency
/// from the original can enter the stored copy.
final class Area {
  const Area(this.left, this.top, this.right, this.bottom);
  const Area.all() : this(0, 0, 1, 1);
  final double left, top, right, bottom;
  bool get valid =>
      left >= 0 &&
      top >= 0 &&
      right <= 1 &&
      bottom <= 1 &&
      left < right &&
      top < bottom;
}

final class LocalPicture {
  const LocalPicture(this.source, this.preview, this.width, this.height);
  final String source;
  final Uint8List preview;
  final int width, height;
}

img.Image _decode(Uint8List bytes) {
  if (bytes.length < 16 || bytes.length > 12000000) {
    throw const FormatException();
  }
  final img.Decoder decoder;
  if (bytes[0] == 137) {
    decoder = img.PngDecoder();
  } else if (bytes[0] == 255 && bytes[1] == 216) {
    decoder = img.JpegDecoder();
  } else if (ascii.decode(bytes.sublist(0, 4), allowInvalid: true) == 'RIFF' &&
      ascii.decode(bytes.sublist(8, 12), allowInvalid: true) == 'WEBP') {
    decoder = img.WebPDecoder();
  } else {
    throw const FormatException('Unsupported screenshot.');
  }
  final info = decoder.startDecode(bytes);
  if (info == null ||
      info.width < 32 ||
      info.height < 32 ||
      info.numFrames > 1 ||
      info.width > 6000 ||
      info.height > 6000 ||
      info.width * info.height > 12000000) {
    throw const FormatException();
  }
  final original = decoder.decodeFrame(0);
  if (original == null) throw const FormatException();
  return img.bakeOrientation(original);
}

LocalPicture preparePicture(Uint8List bytes) {
  final picture = _decode(bytes);
  final width = picture.width, height = picture.height;
  final scaled = math.max(width, height) > 1200
      ? img.copyResize(
          picture,
          width: width >= height ? 1200 : null,
          height: height > width ? 1200 : null,
        )
      : picture;
  final safe = img.Image(width: scaled.width, height: scaled.height);
  img.fill(safe, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(safe, scaled);
  return LocalPicture(
    imageDigest(bytes),
    img.encodeJpg(safe, quality: 85),
    width,
    height,
  );
}

Uint8List cropPicture(Uint8List bytes, Area crop, List<Area> masks) {
  if (!crop.valid || masks.length > 20 || masks.any((a) => !a.valid)) {
    throw const FormatException();
  }
  final src = _decode(bytes);
  final x = (src.width * crop.left).ceil();
  final y = (src.height * crop.top).ceil();
  final w = (src.width * crop.right).floor() - x;
  final h = (src.height * crop.bottom).floor() - y;
  if (w < 32 || h < 32) throw const FormatException();
  final clean = img.Image(width: w, height: h);
  img.fill(clean, color: img.ColorRgb8(255, 255, 255));
  img.compositeImage(
    clean,
    src,
    srcX: x,
    srcY: y,
    srcW: w,
    srcH: h,
    dstW: w,
    dstH: h,
  );
  for (final mask in masks) {
    final l = (src.width * mask.left).floor() - x;
    final t = (src.height * mask.top).floor() - y;
    final r = (src.width * mask.right).ceil() - x;
    final b = (src.height * mask.bottom).ceil() - y;
    if (r <= 0 || b <= 0 || l >= w || t >= h) continue;
    img.fillRect(
      clean,
      x1: math.max(l, 0),
      y1: math.max(t, 0),
      x2: math.min(w - 1, r),
      y2: math.min(h - 1, b),
      color: img.ColorRgb8(0, 0, 0),
    );
  }
  for (final side in [2200, 1800, 1400, 1050]) {
    final frame = math.max(w, h) <= side
        ? clean
        : img.copyResize(
            clean,
            width: w >= h ? side : null,
            height: h > w ? side : null,
            interpolation: img.Interpolation.average,
          );
    final jpeg = img.encodeJpg(frame, quality: 88);
    if (jpeg.length <= maxImageBytes) return jpeg;
  }
  throw const FormatException('Crop a smaller area.');
}
