import '../../../capture/domain/entities/capture_mode.dart';
import '../../../plan/domain/entities/floor_plan.dart';
import '../../../plan/domain/entities/floor_plan_extraction.dart';
import '../../../rules/domain/entities/analysis_input.dart';

class BackgroundInfo {
  final CaptureMode captureMode;
  final bool wasPdf;
  final String fileName;
  final String? storagePath;
  final double originX;
  final double originY;
  final double metersPerPixel;
  final double opacity;

  const BackgroundInfo({
    required this.captureMode,
    required this.wasPdf,
    required this.fileName,
    required this.storagePath,
    required this.originX,
    required this.originY,
    required this.metersPerPixel,
    this.opacity = 0.8,
  });

  BackgroundInfo copyWith({
    String? storagePath,
    double? originX,
    double? originY,
    double? metersPerPixel,
    double? opacity,
  }) => BackgroundInfo(
    captureMode: captureMode,
    wasPdf: wasPdf,
    fileName: fileName,
    storagePath: storagePath ?? this.storagePath,
    originX: originX ?? this.originX,
    originY: originY ?? this.originY,
    metersPerPixel: metersPerPixel ?? this.metersPerPixel,
    opacity: opacity ?? this.opacity,
  );
}

class ProjectDocument {
  final FloorPlan floorPlan;
  final BackgroundInfo? background;
  final AnalysisInput? analysis;
  final double? widthM;
  final double? lengthM;
  final double? heightM;
  final String dimensionsSource;
  final FloorPlanExtraction? sourceExtraction;

  const ProjectDocument({
    required this.floorPlan,
    this.background,
    this.analysis,
    this.widthM,
    this.lengthM,
    this.heightM,
    this.dimensionsSource = 'manual',
    this.sourceExtraction,
  });

  ProjectDocument copyWith({BackgroundInfo? background}) => ProjectDocument(
    floorPlan: floorPlan,
    background: background ?? this.background,
    analysis: analysis,
    widthM: widthM,
    lengthM: lengthM,
    heightM: heightM,
    dimensionsSource: dimensionsSource,
    sourceExtraction: sourceExtraction,
  );
}

class SavedProject {
  final String id;
  final String name;
  final ProjectDocument document;
  final bool backgroundUploadFailed;

  const SavedProject({
    required this.id,
    required this.name,
    required this.document,
    this.backgroundUploadFailed = false,
  });
}
