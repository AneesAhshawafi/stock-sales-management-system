import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/features/documents/data/services/offline_document_image_processor.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_corner_points.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_edit_params.dart';

/// Paints a synthetic perspective-warped 4-quadrant card onto a dark background
/// using the exact projective map from unit square -> [corners].
Uint8List _buildPerspectiveQuadTestPng({
  required int width,
  required int height,
  required DocumentCornerPoints corners,
}) {
  final image = img.Image(width: width, height: height, numChannels: 3);
  for (final p in image) {
    p
      ..r = 25
      ..g = 25
      ..b = 25;
  }

  final maxX = width - 1;
  final maxY = height - 1;
  final x0 = corners.topLeft.x * maxX;
  final y0 = corners.topLeft.y * maxY;
  final x1 = corners.topRight.x * maxX;
  final y1 = corners.topRight.y * maxY;
  final x2 = corners.bottomRight.x * maxX;
  final y2 = corners.bottomRight.y * maxY;
  final x3 = corners.bottomLeft.x * maxX;
  final y3 = corners.bottomLeft.y * maxY;

  final dx1 = x1 - x2;
  final dx2 = x3 - x2;
  final sx = x0 - x1 + x2 - x3;
  final dy1 = y1 - y2;
  final dy2 = y3 - y2;
  final sy = y0 - y1 + y2 - y3;
  final det = dx1 * dy2 - dx2 * dy1;
  final g = (sx * dy2 - dx2 * sy) / det;
  final h = (dx1 * sy - sx * dy1) / det;
  final a = x1 - x0 + g * x1;
  final b = x3 - x0 + h * x3;
  final c = x0;
  final d = y1 - y0 + g * y1;
  final e = y3 - y0 + h * y3;
  final f = y0;

  const steps = 320;
  for (var iv = 0; iv <= steps; iv++) {
    final v = iv / steps;
    for (var iu = 0; iu <= steps; iu++) {
      final u = iu / steps;
      final w = g * u + h * v + 1.0;
      final px = ((a * u + b * v + c) / w).round().clamp(0, maxX);
      final py = ((d * u + e * v + f) / w).round().clamp(0, maxY);

      if (u < 0.5 && v < 0.5) {
        image.setPixelRgb(px, py, 240, 20, 20); // Top-left: Red
      } else if (u >= 0.5 && v < 0.5) {
        image.setPixelRgb(px, py, 20, 220, 40); // Top-right: Green
      } else if (u >= 0.5 && v >= 0.5) {
        image.setPixelRgb(px, py, 20, 60, 240); // Bottom-right: Blue
      } else {
        image.setPixelRgb(px, py, 240, 230, 20); // Bottom-left: Yellow
      }
    }
  }

  return Uint8List.fromList(img.encodePng(image));
}

void main() {
  group('OfflineDocumentImageProcessor', () {
    const processor = OfflineDocumentImageProcessor();

    test('rectifies tilted 4-corner perspective quad to upright rectangle preserving quadrant colors', () async {
      const quad = DocumentCornerPoints(
        topLeft: DocumentPoint(0.20, 0.15),
        topRight: DocumentPoint(0.85, 0.25),
        bottomRight: DocumentPoint(0.75, 0.85),
        bottomLeft: DocumentPoint(0.10, 0.80),
      );
      final sourceBytes = _buildPerspectiveQuadTestPng(
        width: 200,
        height: 160,
        corners: quad,
      );

      final outputBytes = await processor.processImage(
        sourceBytes: sourceBytes,
        params: const DocumentEditParams(corners: quad),
      );

      final decoded = img.decodeJpg(outputBytes);
      expect(decoded, isNotNull);
      expect(decoded!.width, greaterThan(100));
      expect(decoded.height, greaterThan(90));

      // Verify each rectified quadrant center matches its original color.
      final tl = decoded.getPixel(
        (decoded.width * 0.25).round(),
        (decoded.height * 0.25).round(),
      );
      final tr = decoded.getPixel(
        (decoded.width * 0.75).round(),
        (decoded.height * 0.25).round(),
      );
      final br = decoded.getPixel(
        (decoded.width * 0.75).round(),
        (decoded.height * 0.75).round(),
      );
      final bl = decoded.getPixel(
        (decoded.width * 0.25).round(),
        (decoded.height * 0.75).round(),
      );

      expect(tl.r, greaterThan(180));
      expect(tl.g, lessThan(80));
      expect(tl.b, lessThan(80));

      expect(tr.g, greaterThan(170));
      expect(tr.r, lessThan(80));

      expect(br.b, greaterThan(180));
      expect(br.r, lessThan(80));

      expect(bl.r, greaterThan(180));
      expect(bl.g, greaterThan(180));
      expect(bl.b, lessThan(80));
    });

    test(
      'applies 90, 180, 270 clockwise rotations and fine angle rotation',
      () async {
        final src = img.Image(width: 80, height: 40, numChannels: 3);
        for (final p in src) {
          if (p.x < 40 && p.y < 20) {
            p
              ..r = 240
              ..g = 10
              ..b = 10; // TL red
          } else {
            p
              ..r = 240
              ..g = 240
              ..b = 240; // Rest white
          }
        }
        final srcBytes = Uint8List.fromList(img.encodePng(src));

        final rot90 = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcBytes,
            params: const DocumentEditParams(quarterTurns: 1),
          ),
        )!;
        expect(rot90.width, 40);
        expect(rot90.height, 80);
        // TL moves to TR under 90° CW
        final tr90 = rot90.getPixel(30, 15);
        expect(tr90.r, greaterThan(180));
        expect(tr90.g, lessThan(60));

        final rot180 = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcBytes,
            params: const DocumentEditParams(quarterTurns: 2),
          ),
        )!;
        expect(rot180.width, 80);
        expect(rot180.height, 40);
        // TL moves to BR under 180°
        final br180 = rot180.getPixel(65, 30);
        expect(br180.r, greaterThan(180));
        expect(br180.g, lessThan(60));

        final rot270 = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcBytes,
            params: const DocumentEditParams(quarterTurns: 3),
          ),
        )!;
        expect(rot270.width, 40);
        expect(rot270.height, 80);
        // TL moves to BL under 270° CW
        final bl270 = rot270.getPixel(10, 65);
        expect(bl270.r, greaterThan(180));
        expect(bl270.g, lessThan(60));

        final fineRot = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcBytes,
            params: const DocumentEditParams(fineAngleDegrees: 15.0),
          ),
        )!;
        expect(fineRot.width, greaterThan(80));
        expect(fineRot.height, greaterThan(40));
        // Corners outside rotated bounds are filled cleanly with white
        final corner = fineRot.getPixel(0, 0);
        expect(corner.r, greaterThan(230));
        expect(corner.g, greaterThan(230));
        expect(corner.b, greaterThan(230));
      },
    );

    test(
      'adjusts brightness and contrast predictably on JPEG inputs',
      () async {
        final src = img.Image(width: 60, height: 40, numChannels: 3);
        for (final p in src) {
          final v = p.x < 30 ? 70 : 180;
          p
            ..r = v
            ..g = v
            ..b = v;
        }
        final srcJpg = Uint8List.fromList(img.encodeJpg(src, quality: 95));

        final brighter = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcJpg,
            params: const DocumentEditParams(brightness: 0.25),
          ),
        )!;
        final darker = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcJpg,
            params: const DocumentEditParams(brightness: -0.25),
          ),
        )!;
        expect(
          brighter.getPixel(15, 20).r,
          greaterThan(darker.getPixel(15, 20).r + 70),
        );

        final highContrast = img.decodeJpg(
          await processor.processImage(
            sourceBytes: srcJpg,
            params: const DocumentEditParams(contrast: 1.8),
          ),
        )!;
        final darkHalf = highContrast.getPixel(15, 20).r;
        final lightHalf = highContrast.getPixel(45, 20).r;
        expect(darkHalf, lessThan(50));
        expect(lightHalf, greaterThan(210));
      },
    );

    test(
      'clamps output dimensions to maxDimension while preserving aspect ratio',
      () async {
        const boundedProcessor = OfflineDocumentImageProcessor(
          maxDimension: 120,
          useIsolate: false,
        );
        final large = img.Image(width: 400, height: 200, numChannels: 3);
        final bytes = Uint8List.fromList(img.encodePng(large));

        final out = img.decodeJpg(
          await boundedProcessor.processImage(
            sourceBytes: bytes,
            params: DocumentEditParams.identity,
          ),
        )!;
        expect(math.max(out.width, out.height), 120);
        expect(out.width, 120);
        expect(out.height, 60);
      },
    );

    test('bakes EXIF orientation before processing', () async {
      final raw = img.Image(width: 40, height: 80, numChannels: 3);
      for (final p in raw) {
        if (p.y < 40) {
          p
            ..r = 230
            ..g = 30
            ..b = 30;
        } else {
          p
            ..r = 30
            ..g = 30
            ..b = 230;
        }
      }
      // Orientation 6 = 90° CW -> displayed upright image becomes 80x40.
      raw.exif.imageIfd.orientation = 6;
      final jpgWithExif = Uint8List.fromList(img.encodeJpg(raw, quality: 95));

      final bakedOut = img.decodeJpg(
        await processor.processImage(
          sourceBytes: jpgWithExif,
          params: DocumentEditParams.identity,
        ),
      )!;
      expect(bakedOut.width, 80);
      expect(bakedOut.height, 40);
    });

    test('throws DocumentStorageFailure on corrupted image bytes', () async {
      await expectLater(
        processor.processImage(
          sourceBytes: Uint8List.fromList(<int>[0, 1, 2, 3, 4]),
          params: DocumentEditParams.identity,
        ),
        throwsA(isA<DocumentStorageFailure>()),
      );
    });
  });
}
