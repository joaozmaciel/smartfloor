import 'package:flutter_test/flutter_test.dart';
import 'package:smartfloor/features/plan/domain/entities/floor_plan_extraction.dart';

void main() {
  test('round trips normalized walls, openings, rooms and confidence', () {
    final extraction = FloorPlanExtraction.fromJson({
      'imageWidth': 1000,
      'imageHeight': 500,
      'confidence': 'medium',
      'limitations': ['Cotas pequenas ilegíveis'],
      'walls': [
        {
          'id': 'w1',
          'start': [0.1, 0.2],
          'end': [0.9, 0.2],
          'thickness': 0.01,
          'type': 'exterior',
          'confidence': 'high',
        },
      ],
      'openings': [
        {
          'id': 'o1',
          'type': 'door',
          'wallId': 'w1',
          'start': [0.4, 0.2],
          'end': [0.5, 0.2],
          'confidence': 'medium',
        },
      ],
      'rooms': [
        {
          'id': 'r1',
          'name': 'Sala',
          'type': 'living_room',
          'polygon': [
            [0.1, 0.2],
            [0.5, 0.2],
            [0.5, 0.8],
            [0.1, 0.8],
          ],
          'areaM2': 24,
          'confidence': 'high',
        },
      ],
    });

    final copy = FloorPlanExtraction.fromJson(extraction.toJson());
    expect(copy.walls.single.kind, WallKind.exterior);
    expect(copy.openings.single.wallId, 'w1');
    expect(copy.rooms.single.polygon, hasLength(4));
    expect(copy.rooms.single.centroid.x, closeTo(0.3, 1e-10));
    expect(copy.rooms.single.centroid.y, closeTo(0.5, 1e-10));
    expect(copy.confidence, GeometryConfidence.medium);
    final plans = copy.toEditableRooms(fallbackName: 'Cômodo');
    expect(plans.single.name, 'Sala');
    expect(plans.single.vertices.first.x, 2);
    expect(plans.single.vertices.first.y, 2);
  });

  test('rejects normalized points outside page bounds and skips bad items', () {
    expect(() => NormalizedPoint.fromJson([-0.1, 0.5]), throwsFormatException);
    final result = FloorPlanExtraction.fromJson({
      'imageWidth': 1,
      'imageHeight': 1,
      'walls': [
        {
          'id': 'bad',
          'start': [2, 0],
          'end': [1, 1],
        },
      ],
      'rooms': [
        {
          'id': 'bad-room',
          'polygon': [
            [0, 0],
          ],
        },
      ],
    });
    expect(result.walls, isEmpty);
    expect(result.rooms, isEmpty);
    expect(result.hasUsableGeometry, isFalse);
  });
}
