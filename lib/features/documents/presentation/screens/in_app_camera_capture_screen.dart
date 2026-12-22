import 'dart:async';
import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:path/path.dart' as p;
import 'package:stock_sales_management_system/core/presentation/theme/app_colors.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_spacing.dart';
import 'package:stock_sales_management_system/core/presentation/theme/app_typography.dart';
import 'package:stock_sales_management_system/core/presentation/widgets/app_buttons.dart';

import '../services/document_media_picker.dart';

typedef AvailableCamerasLoader = Future<List<CameraDescription>> Function();

/// Full-screen, 100% offline in-app camera powered by Flutter's official
/// `camera` plugin (Android CameraX).
///
/// Capturing inside the app's own `MainActivity` eliminates Android's
/// external-Intent process termination bug so multi-field operation forms never
/// lose state or reset to Home when photographing documents.
class InAppCameraCaptureScreen extends StatefulWidget {
  const InAppCameraCaptureScreen({super.key, this.camerasLoader});

  /// Injectable camera enumeration callback (used in widget tests).
  final AvailableCamerasLoader? camerasLoader;

  /// Pushes [InAppCameraCaptureScreen] as a fullscreen dialog and resolves to
  /// [PickedDocumentMedia] on capture or `null` if cancelled.
  static Future<PickedDocumentMedia?> open(
    BuildContext context, {
    AvailableCamerasLoader? camerasLoader,
  }) {
    return Navigator.of(context).push<PickedDocumentMedia?>(
      MaterialPageRoute<PickedDocumentMedia?>(
        fullscreenDialog: true,
        builder: (_) => InAppCameraCaptureScreen(camerasLoader: camerasLoader),
      ),
    );
  }

  @override
  State<InAppCameraCaptureScreen> createState() =>
      _InAppCameraCaptureScreenState();
}

class _InAppCameraCaptureScreenState extends State<InAppCameraCaptureScreen>
    with WidgetsBindingObserver {
  CameraController? _controller;
  bool _isInitializing = true;
  bool _isCapturing = false;
  bool _isDisposed = false;
  FlashMode _flashMode = FlashMode.auto;
  String? _errorMessage;
  Offset? _focusIndicatorNormalized;
  Timer? _focusIndicatorTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_initCamera());
  }

  @override
  void dispose() {
    _isDisposed = true;
    _focusIndicatorTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    final controller = _controller;
    _controller = null;
    if (controller != null) {
      unawaited(controller.dispose());
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _controller;
    if (state == AppLifecycleState.inactive) {
      if (controller != null) {
        _controller = null;
        unawaited(controller.dispose());
        if (mounted) {
          setState(() {});
        }
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!_isDisposed && !_isInitializing && _controller == null) {
        unawaited(_initCamera());
      }
    }
  }

  Future<void> _initCamera() async {
    if (_isDisposed) return;
    if (mounted) {
      setState(() {
        _isInitializing = true;
        _errorMessage = null;
      });
    }

    final previous = _controller;
    _controller = null;
    if (previous != null) {
      try {
        await previous.dispose();
      } catch (_) {}
    }

    try {
      final loader = widget.camerasLoader ?? availableCameras;
      final cameras = await loader();
      if (_isDisposed || !mounted) return;

      if (cameras.isEmpty) {
        setState(() {
          _isInitializing = false;
          _errorMessage = 'لا توجد كاميرا متاحة على هذا الجهاز.';
        });
        return;
      }

      final rearCamera = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        rearCamera,
        ResolutionPreset.veryHigh,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );

      await controller.initialize();
      if (_isDisposed || !mounted) {
        unawaited(controller.dispose());
        return;
      }

      try {
        await controller.setFlashMode(_flashMode);
      } catch (_) {
        // Some cameras do not support flash control.
      }

      setState(() {
        _controller = controller;
        _isInitializing = false;
        _errorMessage = null;
      });
    } on CameraException catch (e) {
      if (_isDisposed || !mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = _mapCameraError(e);
      });
    } catch (_) {
      if (_isDisposed || !mounted) return;
      setState(() {
        _isInitializing = false;
        _errorMessage = 'تعذر تشغيل الكاميرا. تأكد من عدم استخدامها في تطبيق آخر ثم أعد المحاولة.';
      });
    }
  }

  String _mapCameraError(CameraException error) {
    switch (error.code) {
      case 'CameraAccessDenied':
      case 'CameraAccessDeniedWithoutPrompt':
      case 'CameraAccessRestricted':
        return 'تم رفض إذن الكاميرا. يرجى السماح بالوصول إلى الكاميرا من إعدادات الجهاز ثم إعادة المحاولة.';
      default:
        return 'تعذر تشغيل الكاميرا. يرجى إعادة المحاولة أو اختيار الصورة من المعرض.';
    }
  }

  Future<void> _cycleFlashMode() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized || _isCapturing) {
      return;
    }
    final nextMode = switch (_flashMode) {
      FlashMode.auto => FlashMode.always,
      FlashMode.always => FlashMode.off,
      _ => FlashMode.auto,
    };
    try {
      await controller.setFlashMode(nextMode);
      if (mounted) {
        setState(() => _flashMode = nextMode);
      }
    } catch (_) {
      // Ignore if hardware does not support this flash mode.
    }
  }

  Future<void> _handleTapToFocus(
    TapUpDetails details,
    BoxConstraints constraints,
  ) async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing ||
        constraints.maxWidth <= 0 ||
        constraints.maxHeight <= 0) {
      return;
    }

    final dx = (details.localPosition.dx / constraints.maxWidth).clamp(
      0.0,
      1.0,
    );
    final dy = (details.localPosition.dy / constraints.maxHeight).clamp(
      0.0,
      1.0,
    );
    final point = Offset(dx, dy);

    _focusIndicatorTimer?.cancel();
    if (mounted) {
      setState(() => _focusIndicatorNormalized = point);
    }
    _focusIndicatorTimer = Timer(const Duration(milliseconds: 900), () {
      if (mounted) {
        setState(() => _focusIndicatorNormalized = null);
      }
    });

    try {
      await controller.setFocusPoint(point);
    } catch (_) {}
    try {
      await controller.setExposurePoint(point);
    } catch (_) {}
  }

  Future<void> _capturePhoto() async {
    final controller = _controller;
    if (controller == null ||
        !controller.value.isInitialized ||
        _isCapturing ||
        _isInitializing) {
      return;
    }

    setState(() {
      _isCapturing = true;
      _errorMessage = null;
    });

    try {
      final xFile = await controller.takePicture();
      final bytes = await xFile.readAsBytes();

      // Best-effort cleanup of CameraX temporary capture file.
      try {
        final tempFile = File(xFile.path);
        if (await tempFile.exists()) {
          await tempFile.delete();
        }
      } catch (_) {}

      if (!mounted) return;
      if (bytes.isEmpty) {
        setState(() {
          _isCapturing = false;
          _errorMessage = 'تعذر حفظ الصورة الملتقطة. يرجى المحاولة مرة أخرى.';
        });
        return;
      }

      final fileName = xFile.name.trim().isNotEmpty
          ? xFile.name.trim()
          : p.basename(xFile.path);

      Navigator.of(context).pop(
        PickedDocumentMedia(
          bytes: bytes,
          originalFileName: fileName.isEmpty ? 'document.jpg' : fileName,
          source: DocumentMediaSource.camera,
        ),
      );
    } on CameraException catch (e) {
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
        _errorMessage = _mapCameraError(e);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
        _errorMessage = 'تعذر التقاط الصورة. يرجى المحاولة مرة أخرى.';
      });
    }
  }

  IconData get _flashIcon => switch (_flashMode) {
    FlashMode.always => LucideIcons.zap,
    FlashMode.off => LucideIcons.zapOff,
    _ => LucideIcons.sparkles,
  };

  String get _flashLabel => switch (_flashMode) {
    FlashMode.always => 'فلاش: تشغيل',
    FlashMode.off => 'فلاش: إيقاف',
    _ => 'فلاش: تلقائي',
  };

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final isReady =
        controller != null &&
        controller.value.isInitialized &&
        !_isInitializing;

    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      body: SafeArea(
        child: Column(
          children: <Widget>[
            // Top bar
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              child: Row(
                children: <Widget>[
                  IconButton(
                    key: const Key('camera_close_button'),
                    tooltip: 'إغلاق',
                    onPressed: _isCapturing
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(LucideIcons.x, color: Colors.white),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'تصوير مستند',
                      style: AppTypography.titleMedium.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  if (isReady)
                    TextButton.icon(
                      key: const Key('camera_flash_button'),
                      onPressed: _isCapturing ? null : _cycleFlashMode,
                      icon: Icon(_flashIcon, size: 16, color: Colors.white),
                      label: Text(
                        _flashLabel,
                        style: AppTypography.labelMedium.copyWith(
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Viewfinder / loading / error area
            Expanded(
              child: _errorMessage != null
                  ? _buildErrorState(_errorMessage!)
                  : !isReady
                  ? const Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          CircularProgressIndicator(color: Colors.white),
                          SizedBox(height: AppSpacing.md),
                          Text(
                            'جاري تشغيل الكاميرا...',
                            style: TextStyle(color: Colors.white70),
                          ),
                        ],
                      ),
                    )
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        return GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTapUp: (d) => _handleTapToFocus(d, constraints),
                          child: Stack(
                            fit: StackFit.expand,
                            children: <Widget>[
                              ClipRect(
                                child: FittedBox(
                                  fit: BoxFit.cover,
                                  child: SizedBox(
                                    width:
                                        controller.value.previewSize?.height ??
                                        constraints.maxWidth,
                                    height:
                                        controller.value.previewSize?.width ??
                                        constraints.maxHeight,
                                    child: CameraPreview(controller),
                                  ),
                                ),
                              ),
                              const IgnorePointer(
                                child: _DocumentGuideOverlay(),
                              ),
                              if (_focusIndicatorNormalized != null)
                                IgnorePointer(
                                  child: Positioned(
                                    left:
                                        _focusIndicatorNormalized!.dx *
                                            constraints.maxWidth -
                                        28,
                                    top:
                                        _focusIndicatorNormalized!.dy *
                                            constraints.maxHeight -
                                        28,
                                    child: Container(
                                      width: 56,
                                      height: 56,
                                      decoration: BoxDecoration(
                                        border: Border.all(
                                          color: Colors.amberAccent,
                                          width: 2,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),

            // Bottom shutter bar
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.md,
              ),
              color: const Color(0xFF0F172A),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    _isCapturing
                        ? 'جاري التقاط الصورة...'
                        : 'وجّه الكاميرا نحو المستند واضغط للتصوير',
                    style: AppTypography.bodySmall.copyWith(
                      color: Colors.white70,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Center(
                    child: GestureDetector(
                      key: const Key('camera_shutter_button'),
                      onTap: isReady && !_isCapturing ? _capturePhoto : null,
                      child: Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 4),
                          color: isReady
                              ? Colors.white.withValues(alpha: 0.2)
                              : Colors.white12,
                        ),
                        alignment: Alignment.center,
                        child: _isCapturing
                            ? const SizedBox(
                                width: 28,
                                height: 28,
                                child: CircularProgressIndicator(
                                  strokeWidth: 3,
                                  color: Colors.white,
                                ),
                              )
                            : Container(
                                width: 54,
                                height: 54,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: isReady
                                      ? Colors.white
                                      : Colors.white38,
                                ),
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState(String message) {
    return Center(
      child: Padding(
        padding: AppSpacing.pagePadding,
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            color: const Color(0xFF1E293B),
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            border: Border.all(color: const Color(0xFF334155)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Icon(
                LucideIcons.cameraOff,
                size: 36,
                color: AppColors.warning,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(
                message,
                textAlign: TextAlign.center,
                style: AppTypography.bodyMedium.copyWith(color: Colors.white),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: <Widget>[
                  Expanded(
                    child: PrimaryButton(
                      label: 'إعادة المحاولة',
                      icon: LucideIcons.refreshCw,
                      onPressed: _initCamera,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: SecondaryButton(
                      label: 'إغلاق',
                      icon: LucideIcons.x,
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _DocumentGuideOverlay extends StatelessWidget {
  const _DocumentGuideOverlay();

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(28),
      child: CustomPaint(painter: _DocumentGuidePainter()),
    );
  }
}

class _DocumentGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.75)
      ..strokeWidth = 3
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    const len = 28.0;
    // Top-left
    canvas.drawLine(Offset.zero, const Offset(len, 0), paint);
    canvas.drawLine(Offset.zero, const Offset(0, len), paint);
    // Top-right
    canvas.drawLine(Offset(size.width, 0), Offset(size.width - len, 0), paint);
    canvas.drawLine(Offset(size.width, 0), Offset(size.width, len), paint);
    // Bottom-left
    canvas.drawLine(Offset(0, size.height), Offset(len, size.height), paint);
    canvas.drawLine(
      Offset(0, size.height),
      Offset(0, size.height - len),
      paint,
    );
    // Bottom-right
    canvas.drawLine(
      Offset(size.width, size.height),
      Offset(size.width - len, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(size.width, size.height),
      Offset(size.width, size.height - len),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
