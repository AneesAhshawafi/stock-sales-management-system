import 'document_corner_points.dart';

/// Offline image editing parameters applied to a captured document photo.
class DocumentEditParams {
  const DocumentEditParams({
    this.corners = DocumentCornerPoints.full,
    this.quarterTurns = 0,
    this.fineAngleDegrees = 0.0,
    this.brightness = 0.0,
    this.contrast = 1.0,
  });

  /// Unmodified identity editing parameters.
  static const DocumentEditParams identity = DocumentEditParams();

  static const double minFineAngleDegrees = -45.0;
  static const double maxFineAngleDegrees = 45.0;
  static const double minBrightness = -0.5;
  static const double maxBrightness = 0.5;
  static const double minContrast = 0.5;
  static const double maxContrast = 2.0;

  /// Normalized 4-corner perspective crop quad.
  final DocumentCornerPoints corners;

  /// Clockwise 90-degree rotation count (`0`, `1`, `2`, `3`).
  final int quarterTurns;

  /// Fine rotation angle in degrees (typically `[-45.0, 45.0]`).
  final double fineAngleDegrees;

  /// Additive normalized brightness offset (`0.0` = neutral, `[-0.5, 0.5]`).
  final double brightness;

  /// Contrast multiplier around `0.5` midpoint (`1.0` = neutral, `[0.5, 2.0]`).
  final double contrast;

  /// Normalized quarter turns in `0..3`.
  int get normalizedQuarterTurns => ((quarterTurns % 4) + 4) % 4;

  /// True when no crop, rotation, or tonal edits are active.
  bool get isIdentity =>
      corners.isFullFrame &&
      normalizedQuarterTurns == 0 &&
      fineAngleDegrees.abs() < 1e-6 &&
      brightness.abs() < 1e-6 &&
      (contrast - 1.0).abs() < 1e-6;

  DocumentEditParams copyWith({
    DocumentCornerPoints? corners,
    int? quarterTurns,
    double? fineAngleDegrees,
    double? brightness,
    double? contrast,
  }) {
    return DocumentEditParams(
      corners: corners ?? this.corners,
      quarterTurns: quarterTurns ?? this.quarterTurns,
      fineAngleDegrees: fineAngleDegrees ?? this.fineAngleDegrees,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
    );
  }

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        (other is DocumentEditParams &&
            other.corners == corners &&
            normalizedQuarterTurns == other.normalizedQuarterTurns &&
            other.fineAngleDegrees == fineAngleDegrees &&
            other.brightness == brightness &&
            other.contrast == contrast);
  }

  @override
  int get hashCode => Object.hash(
    corners,
    normalizedQuarterTurns,
    fineAngleDegrees,
    brightness,
    contrast,
  );

  @override
  String toString() {
    return 'DocumentEditParams(corners: $corners, quarterTurns: $quarterTurns, '
        'fineAngleDegrees: $fineAngleDegrees, brightness: $brightness, '
        'contrast: $contrast)';
  }
}
