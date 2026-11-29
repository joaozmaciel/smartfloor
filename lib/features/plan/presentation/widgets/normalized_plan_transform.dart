import 'package:material_ui/material_ui.dart';

import '../../domain/entities/floor_plan_extraction.dart';
import '../../domain/entities/point_2d.dart';
import 'plan_viewport.dart';

/// Faz a ponte entre pontos da página, coordenadas em metros e o canvas.
/// Pan/zoom são mantidos pelo mesmo [PlanViewport] usado pelo editor.
class NormalizedPlanTransform {
  final double pageWidthM;
  final double pageHeightM;
  final PlanViewport viewport;

  const NormalizedPlanTransform({
    required this.pageWidthM,
    required this.pageHeightM,
    required this.viewport,
  });

  Point2D toMeters(NormalizedPoint point) =>
      point.toMeters(widthM: pageWidthM, heightM: pageHeightM);

  Offset toCanvas(NormalizedPoint point) => viewport.toCanvas(toMeters(point));

  NormalizedPoint fromCanvas(Offset point) {
    final meters = viewport.toMeters(point);
    return NormalizedPoint(
      (meters.x / pageWidthM).clamp(0.0, 1.0),
      (meters.y / pageHeightM).clamp(0.0, 1.0),
    );
  }
}
