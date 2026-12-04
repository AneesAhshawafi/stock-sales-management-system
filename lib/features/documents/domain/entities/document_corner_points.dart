import 'dart:math' as math;

import 'package:stock_sales_management_system/core/domain/app_failure.dart';

/// Pure-Dart normalized 2D coordinate in `[0.0, 1.0]` image space.
class DocumentPoint {
  const DocumentPoint(this.x, this.y);

  final double x;
  final double y;

  bool get isFinite => x.isFinite && y.isFinite;

  bool get isInUnitBounds =>
      isFinite && x >= 0.0 && x <= 1.0 && y >= 0.0 && y <= 1.0;

  DocumentPoint clamped() => DocumentPoint(
    x.isFinite ? x.clamp(0.0, 1.0).toDouble() : 0.0,
    y.isFinite ? y.clamp(0.0, 1.0).toDouble() : 0.0,
  );

  double distanceTo(DocumentPoint other) {
    final dx = x - other.x;
    final dy = y - other.y;
    return math.sqrt(dx * dx + dy * dy);
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DocumentPoint && other.x == x && other.y == y);
  }

  @override
  int get hashCode => Object.hash(x, y);

  @override
  String toString() => 'DocumentPoint($x, $y)';
}

/// Normalized `[0.0..1.0]` 4-corner quadrilateral defining perspective crop
/// bounds in clockwise image order (`topLeft`, `topRight`, `bottomRight`, `bottomLeft`).
class DocumentCornerPoints {
  const DocumentCornerPoints({
    required this.topLeft,
    required this.topRight,
    required this.bottomRight,
    required this.bottomLeft,
  });

  /// Full uncropped image bounds.
  static const DocumentCornerPoints full = DocumentCornerPoints(
    topLeft: DocumentPoint(0.0, 0.0),
    topRight: DocumentPoint(1.0, 0.0),
    bottomRight: DocumentPoint(1.0, 1.0),
    bottomLeft: DocumentPoint(0.0, 1.0),
  );

  static const double minEdgeLength = 0.02;
  static const double minNormalizedArea = 0.001;
  static const double _minCrossProduct = 1e-4;

  final DocumentPoint topLeft;
  final DocumentPoint topRight;
  final DocumentPoint bottomRight;
  final DocumentPoint bottomLeft;

  List<DocumentPoint> get asList => <DocumentPoint>[
    topLeft,
    topRight,
    bottomRight,
    bottomLeft,
  ];

  bool get isFullFrame => this == full;

  bool get isInBounds =>
      topLeft.isInUnitBounds &&
      topRight.isInUnitBounds &&
      bottomRight.isInUnitBounds &&
      bottomLeft.isInUnitBounds;

  /// Returns the unsigned normalized area via the shoelace formula.
  double get normalizedArea {
    final pts = asList;
    var sum = 0.0;
    for (var i = 0; i < 4; i++) {
      final a = pts[i];
      final b = pts[(i + 1) % 4];
      sum += (a.x * b.y) - (b.x * a.y);
    }
    return sum.abs() * 0.5;
  }

  /// True when the corners form a strictly convex, non-self-intersecting
  /// clockwise quad in image space (`+x` right, `+y` down).
  bool get isConvex {
    final pts = asList;
    for (var i = 0; i < 4; i++) {
      final p0 = pts[i];
      final p1 = pts[(i + 1) % 4];
      final p2 = pts[(i + 2) % 4];
      final dx1 = p1.x - p0.x;
      final dy1 = p1.y - p0.y;
      final dx2 = p2.x - p1.x;
      final dy2 = p2.y - p1.y;
      final cross = dx1 * dy2 - dy1 * dx2;
      if (!cross.isFinite || cross <= _minCrossProduct) {
        return false;
      }
    }
    return true;
  }

  /// True when every edge and diagonal satisfies [minEdgeLength].
  bool get hasMinimumSize {
    final pts = asList;
    for (var i = 0; i < 4; i++) {
      if (pts[i].distanceTo(pts[(i + 1) % 4]) < minEdgeLength) {
        return false;
      }
    }
    return topLeft.distanceTo(bottomRight) >= minEdgeLength &&
        topRight.distanceTo(bottomLeft) >= minEdgeLength;
  }

  bool get isValid =>
      isInBounds &&
      hasMinimumSize &&
      isConvex &&
      normalizedArea >= minNormalizedArea;

  /// Returns an Arabic error message when invalid, or `null` when valid.
  String? validate() {
    if (!isInBounds) {
      return 'حدود القص خارج نطاق الصورة.';
    }
    if (!hasMinimumSize || normalizedArea < minNormalizedArea) {
      return 'منطقة القص صغيرة جداً.';
    }
    if (!isConvex) {
      return 'حدود القص غير صالحة. تأكد من عدم تقاطع الزوايا.';
    }
    return null;
  }

  /// Throws [ValidationFailure] if [isValid] is false.
  void ensureValid() {
    final error = validate();
    if (error != null) {
      throw ValidationFailure(message: error, code: 'invalid_document_corners');
    }
  }

  DocumentCornerPoints clamped() => DocumentCornerPoints(
    topLeft: topLeft.clamped(),
    topRight: topRight.clamped(),
    bottomRight: bottomRight.clamped(),
    bottomLeft: bottomLeft.clamped(),
  );

  DocumentCornerPoints copyWith({
    DocumentPoint? topLeft,
    DocumentPoint? topRight,
    DocumentPoint? bottomRight,
    DocumentPoint? bottomLeft,
  }) {
    return DocumentCornerPoints(
      topLeft: topLeft ?? this.topLeft,
      topRight: topRight ?? this.topRight,
      bottomRight: bottomRight ?? this.bottomRight,
      bottomLeft: bottomLeft ?? this.bottomLeft,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DocumentCornerPoints &&
            other.topLeft == topLeft &&
            other.topRight == topRight &&
            other.bottomRight == bottomRight &&
            other.bottomLeft == bottomLeft);
  }

  @override
  int get hashCode => Object.hash(topLeft, topRight, bottomRight, bottomLeft);

  @override
  String toString() {
    return 'DocumentCornerPoints(topLeft: $topLeft, topRight: $topRight, '
        'bottomRight: $bottomRight, bottomLeft: $bottomLeft)';
  }
}
