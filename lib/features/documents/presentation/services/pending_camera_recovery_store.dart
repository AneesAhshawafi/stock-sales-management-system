import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../domain/entities/document_type.dart';
import 'document_media_picker.dart';

/// Persisted marker describing the screen & document type that launched the
/// external camera app, so the app can return there if Android recreates the
/// Activity under memory pressure.
class PendingCameraCaptureInfo {
  const PendingCameraCaptureInfo({
    required this.route,
    required this.documentType,
    required this.createdAt,
  });

  final String route;
  final DocumentType documentType;
  final DateTime createdAt;
}

/// Holds a camera photo recovered via `retrieveLostData()` until the matching
/// [DocumentType] attachment field mounts and opens the scanner editor.
class RecoveredCameraCapture {
  const RecoveredCameraCapture({
    required this.documentType,
    required this.media,
  });

  final DocumentType documentType;
  final PickedDocumentMedia media;
}

class RecoveredCameraCaptureNotifier extends Notifier<RecoveredCameraCapture?> {
  @override
  RecoveredCameraCapture? build() => null;

  void setCapture(RecoveredCameraCapture? capture) {
    state = capture;
  }

  void clear() {
    state = null;
  }
}

/// Stores and consumes the lightweight `pending_camera_capture.json` marker
/// file in the temporary directory. All I/O errors are ignored safely so
/// environments without platform channels (such as isolated widget tests)
/// never fail.
abstract final class PendingCameraRecoveryStore {
  static const String _fileName = 'pending_camera_capture.json';

  static Future<Directory> _resolveDir(
    Future<Directory> Function()? directoryProvider,
  ) {
    if (directoryProvider != null) {
      return directoryProvider();
    }
    return getTemporaryDirectory();
  }

  static Future<void> save({
    required String route,
    required DocumentType documentType,
    Future<Directory> Function()? directoryProvider,
    DateTime? now,
  }) async {
    if (route.trim().isEmpty) return;
    try {
      final dir = await _resolveDir(directoryProvider);
      final file = File(p.join(dir.path, _fileName));
      final payload = jsonEncode(<String, Object?>{
        'route': route.trim(),
        'documentType': documentType.dbValue,
        'createdAt': (now ?? DateTime.now()).toIso8601String(),
      });
      await file.writeAsString(payload, flush: true);
    } catch (_) {
      // Ignore safely if temp storage is unavailable.
    }
  }

  static Future<PendingCameraCaptureInfo?> consumeIfFresh({
    Duration maxAge = const Duration(minutes: 15),
    Future<Directory> Function()? directoryProvider,
    DateTime? now,
  }) async {
    try {
      final dir = await _resolveDir(directoryProvider);
      final file = File(p.join(dir.path, _fileName));
      if (!await file.exists()) {
        return null;
      }
      final raw = await file.readAsString();
      try {
        await file.delete();
      } catch (_) {}

      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;

      final route = decoded['route'];
      final docTypeRaw = decoded['documentType'];
      final createdAtRaw = decoded['createdAt'];
      if (route is! String ||
          route.trim().isEmpty ||
          docTypeRaw is! String ||
          createdAtRaw is! String) {
        return null;
      }

      final createdAt = DateTime.tryParse(createdAtRaw);
      if (createdAt == null) return null;
      final referenceNow = now ?? DateTime.now();
      if (referenceNow.difference(createdAt).abs() > maxAge) {
        return null;
      }

      return PendingCameraCaptureInfo(
        route: route.trim(),
        documentType: DocumentType.fromDbValue(docTypeRaw),
        createdAt: createdAt,
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear({
    Future<Directory> Function()? directoryProvider,
  }) async {
    try {
      final dir = await _resolveDir(directoryProvider);
      final file = File(p.join(dir.path, _fileName));
      if (await file.exists()) {
        await file.delete();
      }
    } catch (_) {
      // Ignore safely if temp storage is unavailable.
    }
  }
}
