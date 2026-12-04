import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../../domain/entities/document_corner_points.dart';
import '../../domain/entities/document_edit_params.dart';
import '../../domain/services/document_image_processor.dart';

/// 100% offline image processor backed by pure-Dart `package:image` and
/// running heavy pixel operations inside [Isolate.run].
class OfflineDocumentImageProcessor implements DocumentImageProcessor {
  const OfflineDocumentImageProcessor({
    this.maxDimension = defaultMaxDimension,
    this.jpegQuality = defaultJpegQuality,
    this.useIsolate = true,
  });

  static const int defaultMaxDimension = 2048;
  static const int defaultJpegQuality = 85;

  final int maxDimension;
  final int jpegQuality;
  final bool useIsolate;

  @override
  Future<Uint8List> processImage({
    required Uint8List sourceBytes,
    required DocumentEditParams params,
  }) async {
    if (sourceBytes.isEmpty) {
      throw const DocumentStorageFailure();
    }
    params.corners.ensureValid();

    final request = _ProcessRequest(
      sourceBytes: sourceBytes,
      corners: params.corners,
      quarterTurns: params.normalizedQuarterTurns,
      fineAngleDegrees: params.fineAngleDegrees,
      brightness: params.brightness,
      contrast: params.contrast,
      maxDimension: maxDimension,
      jpegQuality: jpegQuality,
    );

    if (useIsolate) {
      return Isolate.run(() => _processSynchronously(request));
    }
    return _processSynchronously(request);
  }
}

class _ProcessRequest {
  const _ProcessRequest({
    required this.sourceBytes,
    required this.corners,
    required this.quarterTurns,
    required this.fineAngleDegrees,
    required this.brightness,
    required this.contrast,
    required this.maxDimension,
    required this.jpegQuality,
  });

  final Uint8List sourceBytes;
  final DocumentCornerPoints corners;
  final int quarterTurns;
  final double fineAngleDegrees;
  final double brightness;
  final double contrast;
  final int maxDimension;
  final int jpegQuality;
}

Uint8List _processSynchronously(_ProcessRequest req) {
  final decoded = img.decodeImage(req.sourceBytes);
  if (decoded == null) {
    throw const DocumentStorageFailure(
      cause: 'Unsupported or corrupted image bytes.',
    );
  }

  var working = img.bakeOrientation(decoded);
  if (working.hasPalette) {
    working = working.convert(numChannels: working.numChannels);
  }
  if (working.numChannels == 4) {
    working = _flattenOnWhite(working);
  } else if (working.numChannels != 3) {
    working = working.convert(numChannels: 3);
  }

  if (!req.corners.isFullFrame) {
    working = _warpProjectiveQuad(
      working,
      corners: req.corners,
      maxDimension: req.maxDimension,
    );
  } else {
    working = _clampMaxDimension(working, req.maxDimension);
  }

  if (req.quarterTurns != 0) {
    working = img.copyRotate(working, angle: req.quarterTurns * 90.0);
  }

  if (req.fineAngleDegrees.abs() > 0.01) {
    working.backgroundColor = img.ColorRgb8(255, 255, 255);
    working = img.copyRotate(
      working,
      angle: req.fineAngleDegrees,
      interpolation: img.Interpolation.linear,
    );
    working = _clampMaxDimension(working, req.maxDimension);
  }

  if (req.brightness.abs() > 0.001 || (req.contrast - 1.0).abs() > 0.001) {
    _applyBrightnessAndContrast(
      working,
      brightness: req.brightness,
      contrast: req.contrast,
    );
  }

  return Uint8List.fromList(img.encodeJpg(working, quality: req.jpegQuality));
}

img.Image _flattenOnWhite(img.Image src) {
  final out = img.Image(width: src.width, height: src.height, numChannels: 3);
  for (var y = 0; y < src.height; y++) {
    for (var x = 0; x < src.width; x++) {
      final p = src.getPixel(x, y);
      final alpha = p.a.toDouble() / 255.0;
      final invAlpha = 1.0 - alpha;
      final r = (p.r * alpha + 255.0 * invAlpha).round().clamp(0, 255);
      final g = (p.g * alpha + 255.0 * invAlpha).round().clamp(0, 255);
      final b = (p.b * alpha + 255.0 * invAlpha).round().clamp(0, 255);
      out.setPixelRgb(x, y, r, g, b);
    }
  }
  return out;
}

img.Image _clampMaxDimension(img.Image src, int maxDimension) {
  final maxSide = math.max(src.width, src.height);
  if (maxSide <= maxDimension) {
    return src;
  }
  final scale = maxDimension / maxSide;
  final targetW = math.max(1, (src.width * scale).round());
  final targetH = math.max(1, (src.height * scale).round());
  return img.copyResize(
    src,
    width: targetW,
    height: targetH,
    interpolation: img.Interpolation.linear,
  );
}

/// Applies exact 4-corner 3x3 projective homography transforming [corners]
/// in [src] into an upright rectangle bounded by [maxDimension].
img.Image _warpProjectiveQuad(
  img.Image src, {
  required DocumentCornerPoints corners,
  required int maxDimension,
}) {
  final wS = src.width;
  final hS = src.height;
  final maxSrcX = math.max(0, wS - 1).toDouble();
  final maxSrcY = math.max(0, hS - 1).toDouble();

  final x0 = corners.topLeft.x * maxSrcX;
  final y0 = corners.topLeft.y * maxSrcY;
  final x1 = corners.topRight.x * maxSrcX;
  final y1 = corners.topRight.y * maxSrcY;
  final x2 = corners.bottomRight.x * maxSrcX;
  final y2 = corners.bottomRight.y * maxSrcY;
  final x3 = corners.bottomLeft.x * maxSrcX;
  final y3 = corners.bottomLeft.y * maxSrcY;

  double pixelEdge(DocumentPoint a, DocumentPoint b) {
    final dx = (b.x - a.x) * wS;
    final dy = (b.y - a.y) * hS;
    return math.sqrt(dx * dx + dy * dy);
  }

  var rawW = math.max(
    pixelEdge(corners.topLeft, corners.topRight),
    pixelEdge(corners.bottomLeft, corners.bottomRight),
  );
  var rawH = math.max(
    pixelEdge(corners.topLeft, corners.bottomLeft),
    pixelEdge(corners.topRight, corners.bottomRight),
  );

  final largest = math.max(rawW, rawH);
  if (largest > maxDimension) {
    final scale = maxDimension / largest;
    rawW *= scale;
    rawH *= scale;
  }

  final dstW = math.max(1, rawW.round());
  final dstH = math.max(1, rawH.round());

  // Solve unit-square [0,1]^2 -> source quad projective mapping:
  //   sx = (a*u + b*v + c) / (g*u + h*v + 1)
  //   sy = (d*u + e*v + f) / (g*u + h*v + 1)
  final dx1 = x1 - x2;
  final dx2 = x3 - x2;
  final sx = x0 - x1 + x2 - x3;

  final dy1 = y1 - y2;
  final dy2 = y3 - y2;
  final sy = y0 - y1 + y2 - y3;

  final double a, b, c, d, e, f, g, h;
  if (sx.abs() < 1e-9 && sy.abs() < 1e-9) {
    // Affine / parallelogram specialization.
    g = 0.0;
    h = 0.0;
    a = x1 - x0;
    b = x2 - x1;
    c = x0;
    d = y1 - y0;
    e = y2 - y1;
    f = y0;
  } else {
    final det = dx1 * dy2 - dx2 * dy1;
    if (det.abs() < 1e-12) {
      throw const ValidationFailure(
        message: 'حدود القص غير صالحة. تأكد من عدم تقاطع الزوايا.',
        code: 'invalid_document_corners',
      );
    }
    g = (sx * dy2 - dx2 * sy) / det;
    h = (dx1 * sy - sx * dy1) / det;
    a = x1 - x0 + g * x1;
    b = x3 - x0 + h * x3;
    c = x0;
    d = y1 - y0 + g * y1;
    e = y3 - y0 + h * y3;
    f = y0;
  }

  final dst = img.Image(width: dstW, height: dstH, numChannels: 3);
  final invWm1 = dstW > 1 ? 1.0 / (dstW - 1) : 0.0;
  final invHm1 = dstH > 1 ? 1.0 / (dstH - 1) : 0.0;

  final p00 = src.getPixelSafe(0, 0);
  final p10 = src.getPixelSafe(0, 0);
  final p01 = src.getPixelSafe(0, 0);
  final p11 = src.getPixelSafe(0, 0);
  final maxIx = wS - 1;
  final maxIy = hS - 1;

  for (var y = 0; y < dstH; y++) {
    final v = y * invHm1;
    final rowX = b * v + c;
    final rowY = e * v + f;
    final rowW = h * v + 1.0;

    for (var x = 0; x < dstW; x++) {
      final u = x * invWm1;
      final denom = g * u + rowW;
      final safeDenom = denom.abs() < 1e-9 ? 1e-9 : denom;
      final srcX = ((a * u + rowX) / safeDenom).clamp(0.0, maxSrcX);
      final srcY = ((d * u + rowY) / safeDenom).clamp(0.0, maxSrcY);

      final ix = srcX.floor();
      final iy = srcY.floor();
      final nx = ix < maxIx ? ix + 1 : maxIx;
      final ny = iy < maxIy ? iy + 1 : maxIy;
      final fx = srcX - ix;
      final fy = srcY - iy;
      final oneMinusFx = 1.0 - fx;
      final oneMinusFy = 1.0 - fy;

      src
        ..getPixel(ix, iy, p00)
        ..getPixel(nx, iy, p10)
        ..getPixel(ix, ny, p01)
        ..getPixel(nx, ny, p11);

      final w00 = oneMinusFx * oneMinusFy;
      final w10 = fx * oneMinusFy;
      final w01 = oneMinusFx * fy;
      final w11 = fx * fy;

      final r = (p00.r * w00 + p10.r * w10 + p01.r * w01 + p11.r * w11)
          .round()
          .clamp(0, 255);
      final gr = (p00.g * w00 + p10.g * w10 + p01.g * w01 + p11.g * w11)
          .round()
          .clamp(0, 255);
      final bl = (p00.b * w00 + p10.b * w10 + p01.b * w01 + p11.b * w11)
          .round()
          .clamp(0, 255);

      dst.setPixelRgb(x, y, r, gr, bl);
    }
  }

  return dst;
}

void _applyBrightnessAndContrast(
  img.Image image, {
  required double brightness,
  required double contrast,
}) {
  final lut = Uint8List(256);
  for (var i = 0; i < 256; i++) {
    final normalized = i / 255.0;
    final adjusted = (normalized - 0.5) * contrast + 0.5 + brightness;
    lut[i] = (adjusted.clamp(0.0, 1.0) * 255.0).round();
  }

  for (final pixel in image) {
    pixel
      ..r = lut[pixel.r.toInt().clamp(0, 255)]
      ..g = lut[pixel.g.toInt().clamp(0, 255)]
      ..b = lut[pixel.b.toInt().clamp(0, 255)];
  }
}
