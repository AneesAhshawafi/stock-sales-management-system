import 'dart:typed_data';

import 'package:stock_sales_management_system/core/domain/app_failure.dart';

import '../entities/document_edit_params.dart';
import '../services/document_image_processor.dart';

/// Validates [DocumentEditParams] and runs offline 4-corner perspective warp,
/// rotation, and brightness/contrast processing via [DocumentImageProcessor].
class ProcessDocumentImageUseCase {
  const ProcessDocumentImageUseCase(this._processor);

  final DocumentImageProcessor _processor;

  Future<Uint8List> call({
    required Uint8List sourceBytes,
    required DocumentEditParams params,
  }) async {
    if (sourceBytes.isEmpty) {
      throw const DocumentStorageFailure();
    }
    params.corners.ensureValid();

    final normalizedParams = DocumentEditParams(
      corners: params.corners,
      quarterTurns: params.normalizedQuarterTurns,
      fineAngleDegrees: params.fineAngleDegrees
          .clamp(
            DocumentEditParams.minFineAngleDegrees,
            DocumentEditParams.maxFineAngleDegrees,
          )
          .toDouble(),
      brightness: params.brightness
          .clamp(
            DocumentEditParams.minBrightness,
            DocumentEditParams.maxBrightness,
          )
          .toDouble(),
      contrast: params.contrast
          .clamp(DocumentEditParams.minContrast, DocumentEditParams.maxContrast)
          .toDouble(),
    );

    return _processor.processImage(
      sourceBytes: sourceBytes,
      params: normalizedParams,
    );
  }
}
