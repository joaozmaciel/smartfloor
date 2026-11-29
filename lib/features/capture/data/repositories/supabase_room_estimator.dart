import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/room_estimate.dart';
import '../../domain/repositories/room_estimator.dart';

class SupabaseRoomEstimator implements RoomEstimator {
  SupabaseRoomEstimator({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;
  final SupabaseClient _client;

  @override
  Future<RoomEstimate> estimate({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    try {
      final response = await _client.functions
          .invoke(
            'estimate-room-dimensions',
            body: {
              'imageBase64': base64Encode(imageBytes),
              'mimeType': mimeType,
            },
          )
          .timeout(const Duration(seconds: 30));
      if (response.data is! Map) throw EstimateUnavailable();
      return RoomEstimate.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } on FunctionException catch (error) {
      if (error.status == 429) throw EstimateQuotaExceeded();
      throw EstimateUnavailable();
    } on TimeoutException {
      throw EstimateUnavailable();
    } catch (_) {
      throw EstimateUnavailable();
    }
  }
}
