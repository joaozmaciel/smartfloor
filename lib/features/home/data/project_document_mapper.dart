import '../../capture/domain/entities/capture_mode.dart';
import '../../plan/domain/entities/floor_plan.dart';
import '../../plan/domain/entities/floor_plan_extraction.dart';
import '../../plan/domain/entities/plan.dart';
import '../../plan/domain/entities/point_2d.dart';
import '../../rules/domain/entities/analysis_input.dart';
import '../../rules/domain/entities/rule_settings.dart';
import '../../rules/domain/entities/site.dart';
import '../domain/entities/project_document.dart';

class ProjectDocumentMapper {
  ProjectDocumentMapper._();

  static Map<String, dynamic> toJson(ProjectDocument document) => {
    'version': 1,
    'dimensions': {
      'widthM': document.widthM,
      'lengthM': document.lengthM,
      'heightM': document.heightM,
      'source': document.dimensionsSource,
    },
    'sourceExtraction': document.sourceExtraction?.toJson(),
    'floorPlan': {
      'name': document.floorPlan.name,
      'lots': document.floorPlan.lots.map(_planToJson).toList(),
      // Mantém `lot` para leitura por versões antigas do aplicativo.
      'lot': document.floorPlan.lot == null
          ? null
          : _planToJson(document.floorPlan.lot!),
      'rooms': document.floorPlan.rooms.map(_planToJson).toList(),
    },
    'background': document.background == null
        ? null
        : {
            'captureMode': document.background!.captureMode.name,
            'wasPdf': document.background!.wasPdf,
            'fileName': document.background!.fileName,
            'storagePath': document.background!.storagePath,
            'originX': document.background!.originX,
            'originY': document.background!.originY,
            'metersPerPixel': document.background!.metersPerPixel,
            'opacity': document.background!.opacity,
          },
    'analysis': document.analysis == null
        ? null
        : analysisToJson(document.analysis!),
  };

  static Map<String, dynamic> _planToJson(Plan plan) => {
    'name': plan.name,
    'vertices': plan.vertices
        .map((point) => {'x': point.x, 'y': point.y})
        .toList(),
  };

  static ProjectDocument fromJson(Map<String, dynamic> json) {
    if (json['version'] != 1) {
      throw FormatException(
        'Versão de projeto desconhecida: ${json['version']}',
      );
    }
    final Map<String, dynamic> floor = _map(json['floorPlan']);
    final lotJson = floor['lot'];
    final lotsJson = floor['lots'];
    final backgroundJson = json['background'];
    final analysisJson = json['analysis'];
    final dimensions = json['dimensions'] is Map
        ? _map(json['dimensions'])
        : <String, dynamic>{};
    final rawExtraction = json['sourceExtraction'];
    final List<Plan> lots = lotsJson is List
        ? lotsJson.map((value) => _planFromJson(_map(value))).toList()
        : <Plan>[if (lotJson != null) _planFromJson(_map(lotJson))];
    return ProjectDocument(
      floorPlan: FloorPlan.withLots(
        name: floor['name'] as String,
        lots: lots,
        rooms: (_list(floor['rooms']))
            .map((value) => _planFromJson(_map(value)))
            .toList(),
      ),
      background: backgroundJson == null
          ? null
          : _backgroundFromJson(_map(backgroundJson)),
      analysis: analysisJson == null
          ? null
          : analysisFromJson(_map(analysisJson)),
      widthM: (dimensions['widthM'] as num?)?.toDouble(),
      lengthM: (dimensions['lengthM'] as num?)?.toDouble(),
      heightM: (dimensions['heightM'] as num?)?.toDouble(),
      dimensionsSource: dimensions['source'] as String? ?? 'manual',
      sourceExtraction: rawExtraction is Map
          ? FloorPlanExtraction.fromJson(
              Map<String, dynamic>.from(rawExtraction),
            )
          : null,
    );
  }

  static Plan _planFromJson(Map<String, dynamic> json) {
    final vertices = _list(json['vertices']);
    if (vertices.length < 3) {
      throw const FormatException(
        'Polígono precisa de ao menos três vértices.',
      );
    }
    return Plan(
      name: json['name'] as String,
      vertices: vertices.map((value) {
        final point = _map(value);
        return Point2D(
          (point['x'] as num).toDouble(),
          (point['y'] as num).toDouble(),
        );
      }).toList(),
    );
  }

  static BackgroundInfo _backgroundFromJson(Map<String, dynamic> json) =>
      BackgroundInfo(
        captureMode: CaptureMode.values.byName(json['captureMode'] as String),
        wasPdf: json['wasPdf'] as bool,
        fileName: json['fileName'] as String,
        storagePath: json['storagePath'] as String?,
        originX: (json['originX'] as num).toDouble(),
        originY: (json['originY'] as num).toDouble(),
        metersPerPixel: (json['metersPerPixel'] as num).toDouble(),
        opacity: (json['opacity'] as num?)?.toDouble() ?? 0.8,
      );

  static Map<String, dynamic> analysisToJson(AnalysisInput input) => {
    'site': {
      'widthM': input.site.widthM,
      'lengthM': input.site.lengthM,
      'frontSetbackM': input.site.frontSetbackM,
      'leftSetbackM': input.site.leftSetbackM,
    },
    'settings': {
      'minFrontSetbackM': input.settings.minFrontSetbackM,
      'minSideSetbackM': input.settings.minSideSetbackM,
      'minRearSetbackM': input.settings.minRearSetbackM,
      'maxOccupancyPercent': input.settings.maxOccupancyPercent,
    },
  };

  static AnalysisInput analysisFromJson(Map<String, dynamic> json) {
    final site = _map(json['site']);
    final settings = _map(json['settings']);
    double number(Map<String, dynamic> map, String key) =>
        (map[key] as num).toDouble();
    return AnalysisInput(
      site: Site(
        widthM: number(site, 'widthM'),
        lengthM: number(site, 'lengthM'),
        frontSetbackM: number(site, 'frontSetbackM'),
        leftSetbackM: number(site, 'leftSetbackM'),
      ),
      settings: RuleSettings(
        minFrontSetbackM: number(settings, 'minFrontSetbackM'),
        minSideSetbackM: number(settings, 'minSideSetbackM'),
        minRearSetbackM: number(settings, 'minRearSetbackM'),
        maxOccupancyPercent: number(settings, 'maxOccupancyPercent'),
      ),
    );
  }

  static Map<String, dynamic> _map(dynamic value) =>
      Map<String, dynamic>.from(value as Map);
  static List<dynamic> _list(dynamic value) =>
      List<dynamic>.from(value as List);
}
