import 'dart:typed_data';

import '../entities/floor_plan_extraction.dart';

abstract interface class FloorPlanExtractor {
  Future<FloorPlanExtraction> extract({
    required Uint8List imageBytes,
    required String mimeType,
    required int imageWidth,
    required int imageHeight,
  });
}

class FloorPlanExtractionUnavailable implements Exception {}
class FloorPlanExtractionQuotaExceeded implements Exception {}
