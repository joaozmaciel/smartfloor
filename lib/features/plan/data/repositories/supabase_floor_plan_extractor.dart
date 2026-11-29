import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/floor_plan_extraction.dart';
import '../../domain/repositories/floor_plan_extractor.dart';

class SupabaseFloorPlanExtractor implements FloorPlanExtractor {
  SupabaseFloorPlanExtractor({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  @override
  Future<FloorPlanExtraction> extract({
    required Uint8List imageBytes,
    required String mimeType,
    required int imageWidth,
    required int imageHeight,
  }) async {
    try {
      final response = await _client.functions
          .invoke(
            'extract-floor-plan',
            body: {
              'imageBase64': base64Encode(imageBytes),
              'mimeType': mimeType,
              'imageWidth': imageWidth,
              'imageHeight': imageHeight,
            },
          )
          .timeout(const Duration(seconds: 55));
      if (response.data is! Map) throw FloorPlanExtractionUnavailable();
      return FloorPlanExtraction.fromJson(
        Map<String, dynamic>.from(response.data as Map),
      );
    } on FunctionException catch (error) {
      if (error.status == 429) throw FloorPlanExtractionQuotaExceeded();
      throw FloorPlanExtractionUnavailable();
    } on TimeoutException {
      throw FloorPlanExtractionUnavailable();
    } catch (_) {
      throw FloorPlanExtractionUnavailable();
    }
  }
}
