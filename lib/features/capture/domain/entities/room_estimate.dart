enum EstimateConfidence { low, medium, high }

class RoomEstimate {
  final double? widthM;
  final double? lengthM;
  final double? heightM;
  final String? roomType;
  final EstimateConfidence confidence;
  final List<String> references;
  final String notes;

  const RoomEstimate({
    this.widthM,
    this.lengthM,
    this.heightM,
    this.roomType,
    this.confidence = EstimateConfidence.low,
    this.references = const [],
    this.notes = '',
  });

  bool get hasDimensions => widthM != null && lengthM != null;
  bool get isReliableEnough =>
      hasDimensions && confidence != EstimateConfidence.low;

  factory RoomEstimate.fromJson(Map<String, dynamic> json) {
    double? number(Object? value) => value is num ? value.toDouble() : null;
    return RoomEstimate(
      widthM: number(json['widthM']),
      lengthM: number(json['lengthM']),
      heightM: number(json['heightM']),
      roomType: json['roomType'] as String?,
      confidence: EstimateConfidence.values.firstWhere(
        (value) => value.name == json['confidence'],
        orElse: () => EstimateConfidence.low,
      ),
      references: json['references'] is List
          ? (json['references'] as List).whereType<String>().toList()
          : const [],
      notes: json['notes'] as String? ?? '',
    );
  }
}
