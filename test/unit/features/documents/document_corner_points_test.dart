import 'package:flutter_test/flutter_test.dart';
import 'package:stock_sales_management_system/core/domain/app_failure.dart';
import 'package:stock_sales_management_system/features/documents/domain/entities/document_corner_points.dart';

void main() {
  group('DocumentCornerPoints', () {
    test('full frame corners are valid with area 1.0', () {
      const corners = DocumentCornerPoints.full;
      expect(corners.isFullFrame, isTrue);
      expect(corners.isInBounds, isTrue);
      expect(corners.isConvex, isTrue);
      expect(corners.isValid, isTrue);
      expect(corners.validate(), isNull);
      expect(corners.normalizedArea, closeTo(1.0, 1e-9));
    });

    test('tilted convex quadrilateral is valid', () {
      const corners = DocumentCornerPoints(
        topLeft: DocumentPoint(0.15, 0.12),
        topRight: DocumentPoint(0.88, 0.20),
        bottomRight: DocumentPoint(0.82, 0.88),
        bottomLeft: DocumentPoint(0.10, 0.82),
      );
      expect(corners.isFullFrame, isFalse);
      expect(corners.isValid, isTrue);
      expect(corners.validate(), isNull);
      expect(() => corners.ensureValid(), returnsNormally);
    });

    test('rejects out-of-bounds and non-finite coordinates', () {
      const outLeft = DocumentCornerPoints(
        topLeft: DocumentPoint(-0.05, 0.0),
        topRight: DocumentPoint(1.0, 0.0),
        bottomRight: DocumentPoint(1.0, 1.0),
        bottomLeft: DocumentPoint(0.0, 1.0),
      );
      expect(outLeft.isValid, isFalse);
      expect(outLeft.validate(), isNotNull);
      expect(() => outLeft.ensureValid(), throwsA(isA<ValidationFailure>()));

      const nanCorner = DocumentCornerPoints(
        topLeft: DocumentPoint(double.nan, 0.0),
        topRight: DocumentPoint(1.0, 0.0),
        bottomRight: DocumentPoint(1.0, 1.0),
        bottomLeft: DocumentPoint(0.0, 1.0),
      );
      expect(nanCorner.isValid, isFalse);
      expect(nanCorner.clamped().topLeft, const DocumentPoint(0.0, 0.0));
    });

    test('rejects self-intersecting bowtie and concave quadrilaterals', () {
      // Crossed / bowtie quad (topRight and bottomRight swapped)
      const bowtie = DocumentCornerPoints(
        topLeft: DocumentPoint(0.1, 0.1),
        topRight: DocumentPoint(0.9, 0.9),
        bottomRight: DocumentPoint(0.9, 0.1),
        bottomLeft: DocumentPoint(0.1, 0.9),
      );
      expect(bowtie.isConvex, isFalse);
      expect(bowtie.isValid, isFalse);
      expect(() => bowtie.ensureValid(), throwsA(isA<ValidationFailure>()));

      // Concave quad (bottomRight pulled inward across the TL-BL/TR diagonal)
      const concave = DocumentCornerPoints(
        topLeft: DocumentPoint(0.1, 0.1),
        topRight: DocumentPoint(0.9, 0.1),
        bottomRight: DocumentPoint(0.3, 0.3),
        bottomLeft: DocumentPoint(0.1, 0.9),
      );
      expect(concave.isConvex, isFalse);
      expect(concave.isValid, isFalse);
    });

    test('rejects collapsed or tiny-area quads', () {
      const tiny = DocumentCornerPoints(
        topLeft: DocumentPoint(0.50, 0.50),
        topRight: DocumentPoint(0.51, 0.50),
        bottomRight: DocumentPoint(0.51, 0.51),
        bottomLeft: DocumentPoint(0.50, 0.51),
      );
      expect(tiny.hasMinimumSize, isFalse);
      expect(tiny.isValid, isFalse);

      const degenerateLine = DocumentCornerPoints(
        topLeft: DocumentPoint(0.1, 0.5),
        topRight: DocumentPoint(0.9, 0.5),
        bottomRight: DocumentPoint(0.9, 0.5),
        bottomLeft: DocumentPoint(0.1, 0.5),
      );
      expect(degenerateLine.isValid, isFalse);
    });
  });
}
