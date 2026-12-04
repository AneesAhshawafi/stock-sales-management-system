import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';

import '../../domain/entities/document_corner_points.dart';
import '../../domain/entities/document_edit_params.dart';

/// Interactive 4-corner perspective cropper widget rendered over a live
/// preview of rotation and brightness/contrast adjustments.
class DocumentCornerCropper extends StatefulWidget {
  const DocumentCornerCropper({
    required this.imageBytes,
    required this.editParams,
    required this.onCornersChanged,
    super.key,
  });

  final Uint8List imageBytes;
  final DocumentEditParams editParams;
  final ValueChanged<DocumentCornerPoints> onCornersChanged;

  @override
  State<DocumentCornerCropper> createState() => _DocumentCornerCropperState();
}

class _DocumentCornerCropperState extends State<DocumentCornerCropper> {
  static const double _handlePadding = 24.0;
  static const double _handleHitSize = 48.0;

  Size? _imageSize;
  int? _activeCornerIndex;
  int? _activeEdgeIndex;
  Offset? _activeDragDisplayPos;
  Offset? _activeEdgeDragStartA;
  Offset? _activeEdgeDragStartB;
  Offset _activeEdgeCumulativeDelta = Offset.zero;
  int _decodeGeneration = 0;

  @override
  void initState() {
    super.initState();
    _resolveImageSize();
  }

  @override
  void didUpdateWidget(covariant DocumentCornerCropper oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.imageBytes, widget.imageBytes)) {
      _activeCornerIndex = null;
      _activeDragDisplayPos = null;
      _resolveImageSize();
    }
  }

  void _resolveImageSize() {
    final bytes = widget.imageBytes;
    final syncSize = _tryReadHeaderDimensions(bytes);
    if (syncSize != null) {
      _imageSize = syncSize;
    }

    final gen = ++_decodeGeneration;
    ui.decodeImageFromList(bytes, (ui.Image image) {
      final resolved = Size(image.width.toDouble(), image.height.toDouble());
      image.dispose();
      if (!mounted || gen != _decodeGeneration) return;
      if (_imageSize != resolved) {
        setState(() {
          _imageSize = resolved;
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final rawSize = _imageSize ?? const Size(3, 4);
        final turns = widget.editParams.normalizedQuarterTurns;
        final effectiveAspect = turns.isOdd
            ? rawSize.height / rawSize.width
            : rawSize.width / rawSize.height;

        final maxW = math.max(1.0, constraints.maxWidth - _handlePadding * 2);
        final maxH = math.max(1.0, constraints.maxHeight - _handlePadding * 2);

        double drawW;
        double drawH;
        if (maxW / maxH > effectiveAspect) {
          drawH = maxH;
          drawW = drawH * effectiveAspect;
        } else {
          drawW = maxW;
          drawH = drawW / effectiveAspect;
        }

        final imageRect = Rect.fromCenter(
          center: Offset(constraints.maxWidth / 2, constraints.maxHeight / 2),
          width: drawW,
          height: drawH,
        );

        final corners = widget.editParams.corners;
        final displayCorners = <Offset>[
          _toDisplayOffset(corners.topLeft, imageRect, turns),
          _toDisplayOffset(corners.topRight, imageRect, turns),
          _toDisplayOffset(corners.bottomRight, imageRect, turns),
          _toDisplayOffset(corners.bottomLeft, imageRect, turns),
        ];

        const handleKeys = <Key>[
          Key('crop_handle_top_left'),
          Key('crop_handle_top_right'),
          Key('crop_handle_bottom_right'),
          Key('crop_handle_bottom_left'),
        ];

        const edgeKeys = <Key>[
          Key('crop_edge_top'),
          Key('crop_edge_right'),
          Key('crop_edge_bottom'),
          Key('crop_edge_left'),
        ];

        final displayEdgeMidpoints = <Offset>[
          Offset.lerp(displayCorners[0], displayCorners[1], 0.5)!,
          Offset.lerp(displayCorners[1], displayCorners[2], 0.5)!,
          Offset.lerp(displayCorners[2], displayCorners[3], 0.5)!,
          Offset.lerp(displayCorners[3], displayCorners[0], 0.5)!,
        ];

        return Stack(
          children: [
            Positioned.fromRect(
              rect: imageRect,
              child: ClipRect(
                child: Transform.rotate(
                  angle: widget.editParams.fineAngleDegrees * math.pi / 180.0,
                  child: ColorFiltered(
                    colorFilter: ColorFilter.matrix(
                      _buildColorMatrix(
                        brightness: widget.editParams.brightness,
                        contrast: widget.editParams.contrast,
                      ),
                    ),
                    child: RotatedBox(
                      quarterTurns: turns,
                      child: Image.memory(
                        widget.imageBytes,
                        fit: BoxFit.fill,
                        gaplessPlayback: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: DocumentCropOverlayPainter(
                    displayCorners: displayCorners,
                    imageRect: imageRect,
                    activeCornerIndex: _activeCornerIndex,
                    activeEdgeIndex: _activeEdgeIndex,
                  ),
                ),
              ),
            ),
            for (var edge = 0; edge < 4; edge++)
              Positioned(
                left: displayEdgeMidpoints[edge].dx - _handleHitSize / 2,
                top: displayEdgeMidpoints[edge].dy - _handleHitSize / 2,
                width: _handleHitSize,
                height: _handleHitSize,
                child: GestureDetector(
                  key: edgeKeys[edge],
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) {
                    final idxA = edge;
                    final idxB = (edge + 1) % 4;
                    setState(() {
                      _activeEdgeIndex = edge;
                      _activeEdgeDragStartA = displayCorners[idxA];
                      _activeEdgeDragStartB = displayCorners[idxB];
                      _activeEdgeCumulativeDelta = Offset.zero;
                    });
                  },
                  onPanUpdate: (details) =>
                      _handleEdgeDrag(edge, details.delta, imageRect, turns),
                  onPanEnd: (_) {
                    setState(() {
                      _activeEdgeIndex = null;
                      _activeEdgeDragStartA = null;
                      _activeEdgeDragStartB = null;
                      _activeEdgeCumulativeDelta = Offset.zero;
                    });
                  },
                  onPanCancel: () {
                    setState(() {
                      _activeEdgeIndex = null;
                      _activeEdgeDragStartA = null;
                      _activeEdgeDragStartB = null;
                      _activeEdgeCumulativeDelta = Offset.zero;
                    });
                  },
                ),
              ),
            for (var i = 0; i < 4; i++)
              Positioned(
                left: displayCorners[i].dx - _handleHitSize / 2,
                top: displayCorners[i].dy - _handleHitSize / 2,
                width: _handleHitSize,
                height: _handleHitSize,
                child: GestureDetector(
                  key: handleKeys[i],
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) {
                    setState(() {
                      _activeCornerIndex = i;
                      _activeDragDisplayPos = displayCorners[i];
                    });
                  },
                  onPanUpdate: (details) =>
                      _handleCornerDrag(i, details.delta, imageRect, turns),
                  onPanEnd: (_) {
                    setState(() {
                      _activeCornerIndex = null;
                      _activeDragDisplayPos = null;
                    });
                  },
                  onPanCancel: () {
                    setState(() {
                      _activeCornerIndex = null;
                      _activeDragDisplayPos = null;
                    });
                  },
                ),
              ),
          ],
        );
      },
    );
  }

  void _handleCornerDrag(
    int cornerIndex,
    Offset delta,
    Rect imageRect,
    int turns,
  ) {
    final currentPos = _activeDragDisplayPos;
    if (currentPos == null) return;

    final nextDisplay = currentPos + delta;
    _activeDragDisplayPos = nextDisplay;

    final clamped = Offset(
      nextDisplay.dx.clamp(imageRect.left, imageRect.right),
      nextDisplay.dy.clamp(imageRect.top, imageRect.bottom),
    );

    final nextOriginal = _toOriginalPoint(clamped, imageRect, turns);
    final current = widget.editParams.corners;
    final candidate = switch (cornerIndex) {
      0 => current.copyWith(topLeft: nextOriginal),
      1 => current.copyWith(topRight: nextOriginal),
      2 => current.copyWith(bottomRight: nextOriginal),
      _ => current.copyWith(bottomLeft: nextOriginal),
    };

    if (candidate.isValid) {
      widget.onCornersChanged(candidate);
    }
  }

  void _handleEdgeDrag(int edgeIndex, Offset delta, Rect imageRect, int turns) {
    final startA = _activeEdgeDragStartA;
    final startB = _activeEdgeDragStartB;
    if (startA == null || startB == null) return;

    _activeEdgeCumulativeDelta += delta;
    final rawA = startA + _activeEdgeCumulativeDelta;
    final rawB = startB + _activeEdgeCumulativeDelta;

    final clampedA = Offset(
      rawA.dx.clamp(imageRect.left, imageRect.right),
      rawA.dy.clamp(imageRect.top, imageRect.bottom),
    );
    final clampedB = Offset(
      rawB.dx.clamp(imageRect.left, imageRect.right),
      rawB.dy.clamp(imageRect.top, imageRect.bottom),
    );

    final origA = _toOriginalPoint(clampedA, imageRect, turns);
    final origB = _toOriginalPoint(clampedB, imageRect, turns);

    final current = widget.editParams.corners;
    final candidate = switch (edgeIndex) {
      0 => current.copyWith(topLeft: origA, topRight: origB),
      1 => current.copyWith(topRight: origA, bottomRight: origB),
      2 => current.copyWith(bottomRight: origA, bottomLeft: origB),
      _ => current.copyWith(bottomLeft: origA, topLeft: origB),
    };

    if (candidate.isValid) {
      widget.onCornersChanged(candidate);
    }
  }

  static Offset _toDisplayOffset(
    DocumentPoint orig,
    Rect imageRect,
    int quarterTurns,
  ) {
    final (dx, dy) = switch (quarterTurns) {
      1 => (1.0 - orig.y, orig.x),
      2 => (1.0 - orig.x, 1.0 - orig.y),
      3 => (orig.y, 1.0 - orig.x),
      _ => (orig.x, orig.y),
    };
    return Offset(
      imageRect.left + dx * imageRect.width,
      imageRect.top + dy * imageRect.height,
    );
  }

  static DocumentPoint _toOriginalPoint(
    Offset displayPos,
    Rect imageRect,
    int quarterTurns,
  ) {
    final sx = ((displayPos.dx - imageRect.left) / imageRect.width)
        .clamp(0.0, 1.0)
        .toDouble();
    final sy = ((displayPos.dy - imageRect.top) / imageRect.height)
        .clamp(0.0, 1.0)
        .toDouble();

    return switch (quarterTurns) {
      1 => DocumentPoint(sy, 1.0 - sx),
      2 => DocumentPoint(1.0 - sx, 1.0 - sy),
      3 => DocumentPoint(1.0 - sy, sx),
      _ => DocumentPoint(sx, sy),
    };
  }

  static List<double> _buildColorMatrix({
    required double brightness,
    required double contrast,
  }) {
    final c = contrast;
    final t = (0.5 * (1.0 - c) + brightness) * 255.0;
    return <double>[
      c, 0, 0, 0, t, //
      0, c, 0, 0, t, //
      0, 0, c, 0, t, //
      0, 0, 0, 1, 0, //
    ];
  }

  /// Synchronously probes PNG and JPEG headers so initial widget layout has an
  /// accurate aspect ratio on frame 1 before async decoding finishes.
  static Size? _tryReadHeaderDimensions(Uint8List bytes) {
    if (bytes.length >= 24 &&
        bytes[0] == 0x89 &&
        bytes[1] == 0x50 &&
        bytes[2] == 0x4E &&
        bytes[3] == 0x47) {
      final data = ByteData.sublistView(bytes);
      final w = data.getUint32(16, Endian.big);
      final h = data.getUint32(20, Endian.big);
      if (w > 0 && h > 0) {
        return Size(w.toDouble(), h.toDouble());
      }
    }

    if (bytes.length >= 4 && bytes[0] == 0xFF && bytes[1] == 0xD8) {
      var offset = 2;
      while (offset + 4 < bytes.length) {
        if (bytes[offset] != 0xFF) {
          offset++;
          continue;
        }
        final marker = bytes[offset + 1];
        if (marker == 0xD8 || marker == 0xD9 || marker == 0x00) {
          offset += 2;
          continue;
        }
        if (offset + 4 >= bytes.length) break;
        final length = (bytes[offset + 2] << 8) | bytes[offset + 3];
        if ((marker >= 0xC0 && marker <= 0xC3) && offset + 9 < bytes.length) {
          final h = (bytes[offset + 5] << 8) | bytes[offset + 6];
          final w = (bytes[offset + 7] << 8) | bytes[offset + 8];
          if (w > 0 && h > 0) {
            return Size(w.toDouble(), h.toDouble());
          }
          break;
        }
        if (length < 2) break;
        offset += 2 + length;
      }
    }
    return null;
  }
}

/// CustomPainter rendering the darkened outside scrim, quad border, 3x3 guide
/// gridlines, and 4 circular corner drag handles.
class DocumentCropOverlayPainter extends CustomPainter {
  const DocumentCropOverlayPainter({
    required this.displayCorners,
    required this.imageRect,
    this.activeCornerIndex,
    this.activeEdgeIndex,
  });

  final List<Offset> displayCorners;
  final Rect imageRect;
  final int? activeCornerIndex;
  final int? activeEdgeIndex;

  @override
  void paint(Canvas canvas, Size size) {
    if (displayCorners.length != 4) return;

    final quadPath = Path()
      ..moveTo(displayCorners[0].dx, displayCorners[0].dy)
      ..lineTo(displayCorners[1].dx, displayCorners[1].dy)
      ..lineTo(displayCorners[2].dx, displayCorners[2].dy)
      ..lineTo(displayCorners[3].dx, displayCorners[3].dy)
      ..close();

    final scrimPath = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(imageRect)
      ..addPath(quadPath, Offset.zero);

    canvas.drawPath(
      scrimPath,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.52)
        ..style = PaintingStyle.fill,
    );

    // Subtle 3x3 alignment grid inside the selected quad.
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..strokeWidth = 1.0;
    for (final t in const <double>[1 / 3, 2 / 3]) {
      final top = Offset.lerp(displayCorners[0], displayCorners[1], t)!;
      final bottom = Offset.lerp(displayCorners[3], displayCorners[2], t)!;
      canvas.drawLine(top, bottom, gridPaint);

      final left = Offset.lerp(displayCorners[0], displayCorners[3], t)!;
      final right = Offset.lerp(displayCorners[1], displayCorners[2], t)!;
      canvas.drawLine(left, right, gridPaint);
    }

    // Crisp quad outline.
    canvas.drawPath(
      quadPath,
      Paint()
        ..color = (activeCornerIndex != null || activeEdgeIndex != null)
            ? AppColors.primary
            : Colors.white
        ..strokeWidth = 2.0
        ..style = PaintingStyle.stroke,
    );

    // WhatsApp-style edge midpoint pill handles.
    for (var edge = 0; edge < 4; edge++) {
      final a = displayCorners[edge];
      final b = displayCorners[(edge + 1) % 4];
      final mid = Offset.lerp(a, b, 0.5)!;
      final dir = b - a;
      final length = dir.distance;
      if (length < 28) continue;
      final unit = dir / length;
      const halfBar = 12.0;
      final p1 = mid - unit * halfBar;
      final p2 = mid + unit * halfBar;
      final isEdgeActive = edge == activeEdgeIndex;
      canvas.drawLine(
        p1,
        p2,
        Paint()
          ..color = isEdgeActive ? AppColors.secondary : Colors.white
          ..strokeWidth = isEdgeActive ? 5.0 : 4.0
          ..strokeCap = StrokeCap.round,
      );
    }

    // Draggable circular handles.
    for (var i = 0; i < 4; i++) {
      final center = displayCorners[i];
      final isActive = i == activeCornerIndex;
      final radius = isActive ? 12.0 : 10.0;

      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.fill,
      );
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..color = isActive ? AppColors.secondary : AppColors.primary
          ..strokeWidth = isActive ? 3.0 : 2.5
          ..style = PaintingStyle.stroke,
      );
    }
  }

  @override
  bool shouldRepaint(covariant DocumentCropOverlayPainter oldDelegate) {
    if (oldDelegate.activeCornerIndex != activeCornerIndex ||
        oldDelegate.activeEdgeIndex != activeEdgeIndex ||
        oldDelegate.imageRect != imageRect ||
        oldDelegate.displayCorners.length != displayCorners.length) {
      return true;
    }
    for (var i = 0; i < displayCorners.length; i++) {
      if (oldDelegate.displayCorners[i] != displayCorners[i]) {
        return true;
      }
    }
    return false;
  }
}
