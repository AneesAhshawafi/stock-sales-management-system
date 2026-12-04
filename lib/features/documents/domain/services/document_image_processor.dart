import 'dart:typed_data';

import '../entities/document_edit_params.dart';

/// Pure-Dart contract for 100% offline document image processing:
/// 4-corner projective perspective warp, rotation, tonal enhancement,
/// and bounded JPEG encoding.
abstract interface class DocumentImageProcessor {
  /// Processes [sourceBytes] according to [params] and returns encoded JPEG bytes.
  Future<Uint8List> processImage({
    required Uint8List sourceBytes,
    required DocumentEditParams params,
  });
}
