import 'dart:typed_data';

import '../entities/room_estimate.dart';

abstract interface class RoomEstimator {
  Future<RoomEstimate> estimate({
    required Uint8List imageBytes,
    required String mimeType,
  });
}

class EstimateQuotaExceeded implements Exception {}

class EstimateUnavailable implements Exception {}
