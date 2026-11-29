import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:smartfloor/features/capture/data/room_image_preparer.dart';
import 'package:smartfloor/features/capture/domain/entities/room_estimate.dart';

void main() {
  test('RoomEstimate safely parses confidence and numeric values', () {
    final estimate = RoomEstimate.fromJson({
      'widthM': 3,
      'lengthM': 5.2,
      'confidence': 'unexpected',
    });
    expect(estimate.widthM, 3.0);
    expect(estimate.lengthM, 5.2);
    expect(estimate.heightM, isNull);
    expect(estimate.confidence, EstimateConfidence.low);
    expect(estimate.references, isEmpty);
    expect(estimate.isReliableEnough, isFalse);
  });

  test(
    'image signatures are detected and small supported files pass through',
    () async {
      final bytes = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
      expect(detectRoomImageMimeType(bytes), 'image/png');
      final prepared = await prepareRoomImage(Uint8List.fromList(bytes));
      expect(prepared.mimeType, 'image/png');
      expect(prepared.bytes, bytes);
      expect(detectRoomImageMimeType([0xff, 0xd8, 0xff]), 'image/jpeg');
      expect(
        detectRoomImageMimeType([
          ...'RIFF'.codeUnits,
          0,
          0,
          0,
          0,
          ...'WEBP'.codeUnits,
        ]),
        'image/webp',
      );
    },
  );
}
