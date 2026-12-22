import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:stock_sales_management_system/core/domain/app_failure.dart';

/// Supported offline capture/selection sources for document attachments.
enum DocumentMediaSource { camera, gallery }

/// Result returned by [DocumentMediaPicker] containing raw image bytes and
/// metadata.
class PickedDocumentMedia {
  const PickedDocumentMedia({
    required this.bytes,
    required this.originalFileName,
    required this.source,
  });

  final Uint8List bytes;
  final String originalFileName;
  final DocumentMediaSource source;
}

/// Presentation-layer abstraction over camera/gallery image selection so
/// tests can inject synthetic image bytes cleanly without platform channels.
abstract interface class DocumentMediaPicker {
  Future<PickedDocumentMedia?> pickDocument(DocumentMediaSource source);

  /// Recovers a captured photo when Android terminates and recreates the
  /// host Activity while the external camera app is open.
  Future<PickedDocumentMedia?> retrieveLostDocument();
}

/// Default [DocumentMediaPicker] backed by `package:image_picker`.
class ImagePickerDocumentMediaPicker implements DocumentMediaPicker {
  ImagePickerDocumentMediaPicker({ImagePicker? imagePicker})
    : _imagePicker = imagePicker ?? ImagePicker();

  final ImagePicker _imagePicker;

  static const double _maxPickDimension = 2048;
  static const int _pickImageQuality = 88;

  @override
  Future<PickedDocumentMedia?> pickDocument(DocumentMediaSource source) async {
    final pickerSource = switch (source) {
      DocumentMediaSource.camera => ImageSource.camera,
      DocumentMediaSource.gallery => ImageSource.gallery,
    };

    try {
      final file = await _imagePicker.pickImage(
        source: pickerSource,
        maxWidth: _maxPickDimension,
        maxHeight: _maxPickDimension,
        imageQuality: _pickImageQuality,
        requestFullMetadata: false,
      );
      if (file == null) {
        return null;
      }

      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        throw const DocumentStorageFailure(
          cause: 'Picked image file was empty.',
        );
      }

      final resolvedName = file.name.trim().isNotEmpty
          ? file.name.trim()
          : p.basename(file.path);

      return PickedDocumentMedia(
        bytes: bytes,
        originalFileName: resolvedName.isEmpty ? 'document.jpg' : resolvedName,
        source: source,
      );
    } on AppFailure {
      rethrow;
    } on PlatformException catch (error) {
      throw DocumentStorageFailure(cause: error);
    } catch (error) {
      throw DocumentStorageFailure(cause: error);
    }
  }

  @override
  Future<PickedDocumentMedia?> retrieveLostDocument() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    try {
      final response = await _imagePicker.retrieveLostData();
      if (response.isEmpty || response.file == null) {
        return null;
      }
      final file = response.file!;
      final bytes = await file.readAsBytes();
      if (bytes.isEmpty) {
        return null;
      }
      final resolvedName = file.name.trim().isNotEmpty
          ? file.name.trim()
          : p.basename(file.path);
      return PickedDocumentMedia(
        bytes: bytes,
        originalFileName: resolvedName.isEmpty ? 'document.jpg' : resolvedName,
        source: DocumentMediaSource.camera,
      );
    } catch (_) {
      return null;
    }
  }
}
