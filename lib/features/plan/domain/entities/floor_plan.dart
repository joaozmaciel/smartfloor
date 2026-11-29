import 'dart:math' as math;

import 'plan.dart';
import 'point_2d.dart';

class VertexRef {
  final int owner;
  final int index;

  const VertexRef(this.owner, this.index);
  const VertexRef.lot(int lotIndex, this.index) : owner = -lotIndex - 1;

  bool get isLot => owner < 0;
  int get lotIndex => -owner - 1;
}

/// Modelo imutável do terreno e dos cômodos desenhados.
class FloorPlan {
  static const int lotOwner = -1;
  static const int maxGeneratedRoomCount = 12;

  final String name;
  final Plan? lot;
  final List<Plan> additionalLots;
  final List<Plan> rooms;

  const FloorPlan({
    required this.name,
    this.lot,
    this.additionalLots = const [],
    this.rooms = const [],
  });

  factory FloorPlan.withLots({
    required String name,
    required List<Plan> lots,
    List<Plan> rooms = const [],
  }) => FloorPlan(
    name: name,
    lot: lots.isEmpty ? null : lots.first,
    additionalLots: lots.length < 2 ? const [] : lots.sublist(1),
    rooms: rooms,
  );

  List<Plan> get lots =>
      List.unmodifiable([if (lot != null) lot!, ...additionalLots]);

  factory FloorPlan.fromRoomCount({
    required String name,
    required double widthM,
    required double lengthM,
    required int roomCount,
  }) {
    if (!widthM.isFinite || widthM <= 0 || !lengthM.isFinite || lengthM <= 0) {
      throw ArgumentError('As dimensões precisam ser maiores que zero.');
    }
    if (roomCount <= 0) {
      throw ArgumentError.value(
        roomCount,
        'roomCount',
        'Deve ser maior que zero.',
      );
    }
    if (roomCount > maxGeneratedRoomCount) {
      throw ArgumentError.value(
        roomCount,
        'roomCount',
        'O máximo é $maxGeneratedRoomCount cômodos.',
      );
    }

    int rows = math.sqrt(roomCount).floor();
    while (roomCount % rows != 0) {
      rows--;
    }
    final int columns = roomCount ~/ rows;
    final double roomWidthM = widthM / columns;
    final double roomLengthM = lengthM / rows;
    final List<Plan> rooms = [];

    for (int row = 0; row < rows; row++) {
      for (int column = 0; column < columns; column++) {
        final int index = row * columns + column;
        rooms.add(
          Plan(
            name: roomCount == 1 ? name : 'Cômodo ${index + 1}',
            vertices: [
              Point2D(column * roomWidthM, row * roomLengthM),
              Point2D((column + 1) * roomWidthM, row * roomLengthM),
              Point2D((column + 1) * roomWidthM, (row + 1) * roomLengthM),
              Point2D(column * roomWidthM, (row + 1) * roomLengthM),
            ],
          ),
        );
      }
    }

    return FloorPlan(name: name, rooms: rooms);
  }
  FloorPlan withName(String newName) => FloorPlan(
    name: newName,
    lot: lot,
    additionalLots: additionalLots,
    rooms: rooms,
  );

  FloorPlan withLot(Plan? newLot) =>
      FloorPlan(name: name, lot: newLot, rooms: rooms);

  FloorPlan addLot(Plan newLot) =>
      FloorPlan.withLots(name: name, lots: [...lots, newLot], rooms: rooms);

  FloorPlan addRoom(Plan room) => FloorPlan(
    name: name,
    lot: lot,
    additionalLots: additionalLots,
    rooms: [...rooms, room],
  );

  FloorPlan replaceRoom(int index, Plan room) {
    final List<Plan> updated = List.of(rooms);
    updated[index] = room;
    return FloorPlan(
      name: name,
      lot: lot,
      additionalLots: additionalLots,
      rooms: updated,
    );
  }

  FloorPlan removeRoom(int index) {
    final List<Plan> updated = List.of(rooms)..removeAt(index);
    return FloorPlan(
      name: name,
      lot: lot,
      additionalLots: additionalLots,
      rooms: updated,
    );
  }

  /// Escala toda a geometria ao redor de [origin], mantendo sua topologia.
  FloorPlan scaledAbout(Point2D origin, double factor) {
    if (!factor.isFinite || factor <= 0) {
      throw ArgumentError.value(factor, 'factor', 'Deve ser maior que zero.');
    }
    Point2D scale(Point2D point) => Point2D(
      origin.x + (point.x - origin.x) * factor,
      origin.y + (point.y - origin.y) * factor,
    );
    final List<Plan> scaledLots = lots
        .map(
          (item) => Plan(
            name: item.name,
            vertices: item.vertices.map(scale).toList(),
          ),
        )
        .toList();
    return FloorPlan.withLots(
      name: name,
      lots: scaledLots,
      rooms: rooms
          .map(
            (room) => Plan(
              name: room.name,
              vertices: room.vertices.map(scale).toList(),
            ),
          )
          .toList(),
    );
  }

  Point2D vertexAt(VertexRef ref) => ref.isLot
      ? lots[ref.lotIndex].vertices[ref.index]
      : rooms[ref.owner].vertices[ref.index];

  List<VertexRef> roomVerticesAt(Point2D point, {double toleranceM = 0.01}) {
    final List<VertexRef> result = [];
    for (int room = 0; room < rooms.length; room++) {
      for (int vertex = 0; vertex < rooms[room].vertices.length; vertex++) {
        if (rooms[room].vertices[vertex].distanceTo(point) <= toleranceM) {
          result.add(VertexRef(room, vertex));
        }
      }
    }
    return result;
  }

  List<VertexRef> lotVerticesAt(Point2D point, {double toleranceM = 0.01}) {
    final List<VertexRef> result = [];
    for (int lotIndex = 0; lotIndex < lots.length; lotIndex++) {
      for (int vertex = 0; vertex < lots[lotIndex].vertices.length; vertex++) {
        if (lots[lotIndex].vertices[vertex].distanceTo(point) <= toleranceM) {
          result.add(VertexRef.lot(lotIndex, vertex));
        }
      }
    }
    return result;
  }

  FloorPlan moveVertices(Iterable<VertexRef> refs, Point2D to) {
    final List<Plan> newLots = List.of(lots);
    final List<Plan> newRooms = List.of(rooms);
    for (final VertexRef ref in refs) {
      if (ref.isLot) {
        if (ref.lotIndex >= newLots.length) {
          throw StateError('Não há terreno para mover este vértice.');
        }
        newLots[ref.lotIndex] = newLots[ref.lotIndex].moveVertex(ref.index, to);
      } else {
        newRooms[ref.owner] = newRooms[ref.owner].moveVertex(ref.index, to);
      }
    }
    return FloorPlan.withLots(name: name, lots: newLots, rooms: newRooms);
  }

  FloorPlan setRoomWallLength(int roomIndex, int wallIndex, double newLengthM) {
    final Plan room = rooms[roomIndex];
    final int endIndex = (wallIndex + 1) % room.vertices.length;
    final Point2D oldEnd = room.vertices[endIndex];
    final Plan changed = room.withWallLength(wallIndex, newLengthM);
    return moveVertices(roomVerticesAt(oldEnd), changed.vertices[endIndex]);
  }

  double get builtAreaM2 => rooms.fold(0.0, (sum, room) => sum + room.areaM2);

  bool get hasRooms => rooms.isNotEmpty;

  List<Point2D> get allVertices => [
    for (final Plan item in lots) ...item.vertices,
    for (final Plan room in rooms) ...room.vertices,
  ];

  Plan? buildingBoundingBox() {
    if (rooms.isEmpty) return null;
    double minX = rooms.first.minX;
    double maxX = rooms.first.maxX;
    double minY = rooms.first.minY;
    double maxY = rooms.first.maxY;
    for (final Plan room in rooms) {
      if (room.minX < minX) minX = room.minX;
      if (room.maxX > maxX) maxX = room.maxX;
      if (room.minY < minY) minY = room.minY;
      if (room.maxY > maxY) maxY = room.maxY;
    }
    return Plan(
      name: 'Construção',
      vertices: [
        Point2D(minX, minY),
        Point2D(maxX, minY),
        Point2D(maxX, maxY),
        Point2D(minX, maxY),
      ],
    );
  }
}
