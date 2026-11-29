import 'plan.dart';
import 'point_2d.dart';

enum WallKind { exterior, interior, unknown }

enum OpeningKind { door, window, unknown }

enum GeometryConfidence { low, medium, high }

/// Coordenada normalizada na página original: (0, 0) é o canto superior esquerdo.
class NormalizedPoint {
  final double x;
  final double y;

  const NormalizedPoint(this.x, this.y);

  factory NormalizedPoint.fromJson(Object? value) {
    if (value is! List ||
        value.length != 2 ||
        value[0] is! num ||
        value[1] is! num) {
      throw const FormatException('Ponto normalizado inválido.');
    }
    final x = (value[0] as num).toDouble();
    final y = (value[1] as num).toDouble();
    if (!x.isFinite || !y.isFinite || x < 0 || x > 1 || y < 0 || y > 1) {
      throw const FormatException('Coordenadas precisam estar entre 0 e 1.');
    }
    return NormalizedPoint(x, y);
  }

  List<double> toJson() => [x, y];

  NormalizedPoint copyWith({double? x, double? y}) =>
      NormalizedPoint(x ?? this.x, y ?? this.y);

  Point2D toMeters({required double widthM, required double heightM}) =>
      Point2D(x * widthM, y * heightM);
}

class WallSegment {
  final String id;
  final NormalizedPoint start;
  final NormalizedPoint end;
  final double thickness;
  final WallKind kind;
  final GeometryConfidence confidence;

  const WallSegment({
    required this.id,
    required this.start,
    required this.end,
    this.thickness = 0.008,
    this.kind = WallKind.unknown,
    this.confidence = GeometryConfidence.low,
  });

  factory WallSegment.fromJson(Map<String, dynamic> json) => WallSegment(
    id: json['id'] as String,
    start: NormalizedPoint.fromJson(json['start']),
    end: NormalizedPoint.fromJson(json['end']),
    thickness: (_finiteNumber(json['thickness']) ?? 0.008)
        .clamp(0.001, 0.1)
        .toDouble(),
    kind: _enumValue(WallKind.values, json['type'], WallKind.unknown),
    confidence: _enumValue(
      GeometryConfidence.values,
      json['confidence'],
      GeometryConfidence.low,
    ),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'start': start.toJson(),
    'end': end.toJson(),
    'thickness': thickness,
    'type': kind.name,
    'confidence': confidence.name,
  };

  WallSegment copyWith({
    String? id,
    NormalizedPoint? start,
    NormalizedPoint? end,
    double? thickness,
    WallKind? kind,
    GeometryConfidence? confidence,
  }) => WallSegment(
    id: id ?? this.id,
    start: start ?? this.start,
    end: end ?? this.end,
    thickness: thickness ?? this.thickness,
    kind: kind ?? this.kind,
    confidence: confidence ?? this.confidence,
  );
}

class FloorPlanOpening {
  final String id;
  final OpeningKind kind;
  final String? wallId;
  final NormalizedPoint start;
  final NormalizedPoint end;
  final GeometryConfidence confidence;

  const FloorPlanOpening({
    required this.id,
    required this.kind,
    required this.start,
    required this.end,
    this.wallId,
    this.confidence = GeometryConfidence.low,
  });

  factory FloorPlanOpening.fromJson(Map<String, dynamic> json) =>
      FloorPlanOpening(
        id: json['id'] as String,
        kind: _enumValue(OpeningKind.values, json['type'], OpeningKind.unknown),
        wallId: json['wallId'] as String?,
        start: NormalizedPoint.fromJson(json['start']),
        end: NormalizedPoint.fromJson(json['end']),
        confidence: _enumValue(
          GeometryConfidence.values,
          json['confidence'],
          GeometryConfidence.low,
        ),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': kind.name,
    'wallId': wallId,
    'start': start.toJson(),
    'end': end.toJson(),
    'confidence': confidence.name,
  };

  FloorPlanOpening copyWith({
    String? id,
    OpeningKind? kind,
    String? wallId,
    NormalizedPoint? start,
    NormalizedPoint? end,
    GeometryConfidence? confidence,
  }) => FloorPlanOpening(
    id: id ?? this.id,
    kind: kind ?? this.kind,
    wallId: wallId ?? this.wallId,
    start: start ?? this.start,
    end: end ?? this.end,
    confidence: confidence ?? this.confidence,
  );
}

class RoomZone {
  final String id;
  final String name;
  final String type;
  final List<NormalizedPoint> polygon;
  final double? areaM2;
  final GeometryConfidence confidence;

  RoomZone({
    required this.id,
    required this.name,
    required this.type,
    required List<NormalizedPoint> polygon,
    this.areaM2,
    this.confidence = GeometryConfidence.low,
  }) : polygon = List.unmodifiable(polygon);

  double get normalizedArea {
    if (polygon.length < 3) return 0;
    var twiceArea = 0.0;
    for (var index = 0; index < polygon.length; index++) {
      final a = polygon[index];
      final b = polygon[(index + 1) % polygon.length];
      twiceArea += a.x * b.y - b.x * a.y;
    }
    return twiceArea.abs() / 2;
  }

  NormalizedPoint get centroid {
    if (polygon.isEmpty) return const NormalizedPoint(0, 0);
    var twiceArea = 0.0;
    var x = 0.0;
    var y = 0.0;
    for (var index = 0; index < polygon.length; index++) {
      final a = polygon[index];
      final b = polygon[(index + 1) % polygon.length];
      final cross = a.x * b.y - b.x * a.y;
      twiceArea += cross;
      x += (a.x + b.x) * cross;
      y += (a.y + b.y) * cross;
    }
    if (twiceArea.abs() < 1e-12) {
      return NormalizedPoint(
        polygon.fold(0.0, (sum, point) => sum + point.x) / polygon.length,
        polygon.fold(0.0, (sum, point) => sum + point.y) / polygon.length,
      );
    }
    return NormalizedPoint(x / (3 * twiceArea), y / (3 * twiceArea));
  }

  factory RoomZone.fromJson(Map<String, dynamic> json) {
    final points = json['polygon'];
    if (points is! List || points.length < 3) {
      throw const FormatException(
        'Um cômodo precisa de pelo menos três pontos.',
      );
    }
    return RoomZone(
      id: json['id'] as String,
      name: json['name'] as String? ?? '',
      type: json['type'] as String? ?? 'unknown',
      polygon: points.map(NormalizedPoint.fromJson).toList(),
      areaM2: _positiveFiniteNumber(json['areaM2']),
      confidence: _enumValue(
        GeometryConfidence.values,
        json['confidence'],
        GeometryConfidence.low,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'type': type,
    'polygon': polygon.map((point) => point.toJson()).toList(),
    'centroid': centroid.toJson(),
    'areaM2': areaM2,
    'confidence': confidence.name,
  };

  RoomZone copyWith({
    String? id,
    String? name,
    String? type,
    List<NormalizedPoint>? polygon,
    double? areaM2,
    GeometryConfidence? confidence,
  }) => RoomZone(
    id: id ?? this.id,
    name: name ?? this.name,
    type: type ?? this.type,
    polygon: polygon ?? this.polygon,
    areaM2: areaM2 ?? this.areaM2,
    confidence: confidence ?? this.confidence,
  );
}

/// Resultado auditável da IA. Coordenadas sempre se referem à página original.
class FloorPlanExtraction {
  final int imageWidth;
  final int imageHeight;
  final List<WallSegment> walls;
  final List<FloorPlanOpening> openings;
  final List<RoomZone> rooms;
  final GeometryConfidence confidence;
  final List<String> limitations;

  FloorPlanExtraction({
    required this.imageWidth,
    required this.imageHeight,
    required List<WallSegment> walls,
    required List<FloorPlanOpening> openings,
    required List<RoomZone> rooms,
    required this.confidence,
    List<String> limitations = const [],
  }) : walls = List.unmodifiable(walls),
       openings = List.unmodifiable(openings),
       rooms = List.unmodifiable(rooms),
       limitations = List.unmodifiable(limitations);

  bool get hasUsableGeometry =>
      rooms.any((room) => room.polygon.length >= 3) || walls.isNotEmpty;

  factory FloorPlanExtraction.fromJson(Map<String, dynamic> json) =>
      FloorPlanExtraction(
        imageWidth: _positiveFiniteNumber(json['imageWidth'])?.toInt() ?? 1,
        imageHeight: _positiveFiniteNumber(json['imageHeight'])?.toInt() ?? 1,
        walls: _validItems<WallSegment>(json['walls'], WallSegment.fromJson),
        openings: _validItems<FloorPlanOpening>(
          json['openings'],
          FloorPlanOpening.fromJson,
        ),
        rooms: _validItems<RoomZone>(json['rooms'], RoomZone.fromJson),
        confidence: _enumValue(
          GeometryConfidence.values,
          json['confidence'],
          GeometryConfidence.low,
        ),
        limitations: json['limitations'] is List
            ? (json['limitations'] as List)
                  .whereType<String>()
                  .take(12)
                  .toList()
            : const [],
      );

  Map<String, dynamic> toJson() => {
    'imageWidth': imageWidth,
    'imageHeight': imageHeight,
    'walls': walls.map((wall) => wall.toJson()).toList(),
    'openings': openings.map((opening) => opening.toJson()).toList(),
    'rooms': rooms.map((room) => room.toJson()).toList(),
    'confidence': confidence.name,
    'limitations': limitations,
  };

  FloorPlanExtraction copyWith({
    int? imageWidth,
    int? imageHeight,
    List<WallSegment>? walls,
    List<FloorPlanOpening>? openings,
    List<RoomZone>? rooms,
    GeometryConfidence? confidence,
    List<String>? limitations,
  }) => FloorPlanExtraction(
    imageWidth: imageWidth ?? this.imageWidth,
    imageHeight: imageHeight ?? this.imageHeight,
    walls: walls ?? this.walls,
    openings: openings ?? this.openings,
    rooms: rooms ?? this.rooms,
    confidence: confidence ?? this.confidence,
    limitations: limitations ?? this.limitations,
  );

  /// Converte os polígonos normalizados para o sistema de metros do editor.
  /// Mantém a proporção da página; a calibração posterior escala a planta.
  List<Plan> toEditableRooms({
    required String fallbackName,
    double pageWidthM = 20,
  }) {
    if (imageWidth <= 0 ||
        imageHeight <= 0 ||
        !pageWidthM.isFinite ||
        pageWidthM <= 0) {
      throw const FormatException(
        'Dimensões da imagem ou escala inicial inválidas.',
      );
    }
    final pageHeightM = pageWidthM * imageHeight / imageWidth;
    final sharedPoints = <Point2D>[];
    Point2D alignToSharedPoint(Point2D point) {
      for (final existing in sharedPoints) {
        if (existing.distanceTo(point) <= 0.04) return existing;
      }
      sharedPoints.add(point);
      return point;
    }

    return rooms
        .where((room) => room.polygon.length >= 3)
        .map(
          (room) => Plan(
            name: room.name.trim().isEmpty
                ? (room.type == 'unknown' ? fallbackName : room.type)
                : room.name.trim(),
            vertices: room.polygon
                .map(
                  (point) => alignToSharedPoint(
                    point.toMeters(widthM: pageWidthM, heightM: pageHeightM),
                  ),
                )
                .toList(),
          ),
        )
        .toList();
  }
}

double? _finiteNumber(Object? value) {
  if (value is! num) return null;
  final number = value.toDouble();
  return number.isFinite ? number : null;
}

double? _positiveFiniteNumber(Object? value) {
  final number = _finiteNumber(value);
  return number != null && number > 0 ? number : null;
}

T _enumValue<T extends Enum>(List<T> values, Object? value, T fallback) {
  for (final item in values) {
    if (item.name == value) return item;
  }
  return fallback;
}

List<T> _validItems<T>(Object? value, T Function(Map<String, dynamic>) parse) {
  if (value is! List) return const [];
  final result = <T>[];
  for (final item in value.take(500)) {
    if (item is! Map) continue;
    try {
      result.add(parse(Map<String, dynamic>.from(item)));
    } on Object {
      continue;
    }
  }
  return result;
}
