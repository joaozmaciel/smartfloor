import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../../home/domain/repositories/project_repository.dart';
import '../../../home/data/repositories/supabase_project_store.dart';
import '../../../home/domain/entities/project_document.dart';
import '../../../home/domain/repositories/project_store.dart';
import '../../../rules/domain/entities/analysis_input.dart';
import '../../../capture/domain/entities/captured_input.dart';
import '../../../rules/domain/entities/floor_plan_site_analysis.dart';
import '../../../rules/presentation/pages/site_form_page.dart';
import '../../domain/entities/floor_plan.dart';
import '../../domain/entities/floor_plan_extraction.dart';
import '../../domain/entities/floor_plan_data.dart';
import '../../domain/entities/plan.dart';
import '../../domain/entities/point_2d.dart';
import '../widgets/floor_plan_painter.dart';
import 'blueprint_preview_page.dart';
import '../widgets/plan_underlay.dart';
import '../widgets/plan_viewport.dart';

enum _FloorPlanStage { calibrate, lot, rooms }

enum _EditorMode { select, measure }

class FloorPlanEditorPage extends StatefulWidget {
  final FloorPlan initialPlan;
  final String? underlayPath;
  final bool underlayIsPdf;
  final ProjectRepository? projectRepository;
  final double? roomHeightM;
  final double? roomWidthM;
  final double? roomLengthM;
  final String dimensionsSource;
  final bool geometryMatchesUnderlay;
  final double underlayInitialWidthM;
  final FloorPlanExtraction? sourceExtraction;
  final String? projectId;
  final BackgroundInfo? background;
  final PlanUnderlay? initialUnderlay;
  final AnalysisInput? analysis;
  final CapturedInput? input;

  const FloorPlanEditorPage({
    super.key,
    required this.initialPlan,
    this.underlayPath,
    this.underlayIsPdf = false,
    this.projectRepository,
    this.roomHeightM,
    this.roomWidthM,
    this.roomLengthM,
    this.dimensionsSource = 'manual',
    this.geometryMatchesUnderlay = false,
    this.underlayInitialWidthM = 20,
    this.sourceExtraction,
    this.projectId,
    this.background,
    this.initialUnderlay,
    this.analysis,
    this.input,
  });

  @override
  State<FloorPlanEditorPage> createState() => _FloorPlanEditorPageState();
}

class _FloorPlanEditorPageState extends State<FloorPlanEditorPage> {
  static const double _hitRadius = 24;
  static const double _snapStepM = 0.05;
  static const int _maxUndo = 50;

  late FloorPlan _plan;
  PlanUnderlay? _underlay;
  PlanViewport? _viewport;
  Size? _canvasSize;
  _FloorPlanStage _stage = _FloorPlanStage.calibrate;
  _EditorMode _mode = _EditorMode.select;
  final List<FloorPlan> _undoStack = [];
  final List<FloorPlan> _redoStack = [];
  final List<Point2D> _draft = [];
  bool _draftIsLot = false;
  bool _isDrawingRoom = false;
  int? _selectedLot;
  Point2D? _hoverPoint;
  int? _selectedRoom;
  int? _selectedWall;
  int? _selectedVertex;
  List<VertexRef>? _draggedRefs;
  Point2D? _dragStart;
  Map<VertexRef, Point2D>? _movingWallStartPoints;
  Offset? _wallDragStartCanvas;
  Point2D? _calibrationStart;
  Point2D? _calibrationEnd;
  Point2D? _measureStart;
  Point2D? _measureEnd;
  bool _isSaving = false;
  double _underlayOpacity = 0.8;
  ProjectStore? _projectStore;
  ProjectStore get _store => _projectStore ??= SupabaseProjectStore();
  String? _projectId;
  BackgroundInfo? _background;
  BackgroundUpload? _pendingBackground;
  AnalysisInput? _analysis;

  @override
  void initState() {
    super.initState();
    _plan = widget.initialPlan;
    _projectId = widget.projectId;
    _background = widget.background;
    _underlayOpacity = widget.background?.opacity ?? 0.8;
    _analysis = widget.analysis;
    if (widget.initialUnderlay != null) {
      _underlay = widget.initialUnderlay;
      _stage = _drawingStageAfterCalibration;
    } else {
      _stage = widget.underlayPath == null
          ? _drawingStageAfterCalibration
          : _FloorPlanStage.calibrate;
      if (widget.underlayPath case final String path) {
        _loadUnderlay(path);
      }
    }
  }

  Future<void> _loadUnderlay(String path) async {
    try {
      final PlanUnderlay loaded = await PlanUnderlay.load(
        path,
        isPdf: widget.underlayIsPdf,
        initialWidthM: widget.underlayInitialWidthM,
      );
      if (!mounted) {
        loaded.image.dispose();
        return;
      }
      setState(() {
        _underlay = loaded;
        final input = widget.input;
        if (input != null) {
          _pendingBackground = loaded.sourceBytes == null
              ? null
              : BackgroundUpload(
                  bytes: loaded.sourceBytes!,
                  contentType: loaded.contentType,
                );
          _background = BackgroundInfo(
            captureMode: input.mode,
            wasPdf: input.isPdf,
            fileName: input.name,
            storagePath: null,
            originX: loaded.origin.x,
            originY: loaded.origin.y,
            metersPerPixel: loaded.metersPerPixel,
            opacity: _underlayOpacity,
          );
        }
        _viewport = null;
        _canvasSize = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _stage = _drawingStageAfterCalibration;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Não foi possível carregar a referência: $error'),
        ),
      );
    }
  }

  @override
  void dispose() {
    _underlay?.image.dispose();
    super.dispose();
  }

  void _pushUndo() {
    _undoStack.add(_plan);
    _redoStack.clear();
    if (_undoStack.length > _maxUndo) _undoStack.removeAt(0);
  }

  void _undo() {
    if (_undoStack.isEmpty) return;
    setState(() {
      _redoStack.add(_plan);
      _plan = _undoStack.removeLast();
      _draft.clear();
      _hoverPoint = null;
      _selectedLot = null;
      _selectedWall = null;
      _selectedVertex = null;
      _draggedRefs = null;
    });
  }

  void _redo() {
    if (_redoStack.isEmpty) return;
    setState(() {
      _undoStack.add(_plan);
      _plan = _redoStack.removeLast();
      _draft.clear();
      _hoverPoint = null;
      _selectedLot = null;
      _selectedWall = null;
      _selectedVertex = null;
      _draggedRefs = null;
    });
  }

  PlanViewport _fitViewport(Size size) {
    final PlanUnderlay? image = _underlay;
    final List<Point2D> vertices = _plan.allVertices;
    double minX = image?.origin.x ?? 0;
    double minY = image?.origin.y ?? 0;
    double maxX = image?.widthM ?? 10;
    double maxY = image?.heightM ?? 10;
    if (vertices.isNotEmpty) {
      minX = math.min(minX, vertices.map((p) => p.x).reduce(math.min));
      minY = math.min(minY, vertices.map((p) => p.y).reduce(math.min));
      maxX = math.max(maxX, vertices.map((p) => p.x).reduce(math.max));
      maxY = math.max(maxY, vertices.map((p) => p.y).reduce(math.max));
    }
    return PlanViewport.fitBounds(
      minX: minX,
      minY: minY,
      maxX: maxX,
      maxY: maxY,
      canvasSize: size,
      growth: 1.15,
    );
  }

  Point2D _toMeters(Offset position) =>
      _viewport!.toMeters(position).snapTo(_snapStepM);

  void _onTap(Offset position) {
    final PlanViewport? viewport = _viewport;
    if (viewport == null) return;
    final Point2D point = _stage == _FloorPlanStage.calibrate
        ? viewport.toMeters(position)
        : _toMeters(position);

    if (_stage == _FloorPlanStage.calibrate) {
      _onCalibrationTap(point);
      return;
    }
    if (_mode == _EditorMode.measure) {
      setState(() {
        if (_measureStart == null || _measureEnd != null) {
          _measureStart = point;
          _measureEnd = null;
        } else {
          _measureEnd = point;
        }
      });
      return;
    }
    if (_stage == _FloorPlanStage.lot || _draftIsLot) {
      _onPolygonTap(point, lot: true);
      return;
    }
    if (_isDrawingRoom || _draft.isNotEmpty) {
      _onPolygonTap(point, lot: false);
      return;
    }
    _selectAt(position, point);
  }

  void _onCalibrationTap(Point2D point) {
    if (_calibrationStart == null || _calibrationEnd != null) {
      setState(() {
        _calibrationStart = point;
        _calibrationEnd = null;
      });
      return;
    }
    setState(() => _calibrationEnd = point);
    _finishCalibration();
  }

  Future<void> _finishCalibration() async {
    final PlanUnderlay? underlay = _underlay;
    final Point2D? start = _calibrationStart;
    final Point2D? end = _calibrationEnd;
    if (underlay == null || start == null || end == null) return;

    final double imagePixels = start.distanceTo(end) / underlay.metersPerPixel;
    if (imagePixels < 1) {
      _showMessage('Toque em dois pontos diferentes na imagem.');
      setState(() {
        _calibrationStart = null;
        _calibrationEnd = null;
      });
      return;
    }

    final double? distance = await showDialog<double>(
      context: context,
      builder: (_) => const _NumberDialog(
        title: 'Calibrar escala',
        label: 'Distância real entre os pontos',
        suffix: 'm',
      ),
    );
    if (!mounted || distance == null) return;
    final Point2D pivot = underlay.origin;
    final double calibratedMetersPerPixel = distance / imagePixels;
    final double geometryScale =
        calibratedMetersPerPixel / underlay.metersPerPixel;
    if (widget.geometryMatchesUnderlay) _pushUndo();
    setState(() {
      if (widget.geometryMatchesUnderlay) {
        _plan = _plan.scaledAbout(pivot, geometryScale);
      }
      _underlay = PlanUnderlay(
        image: underlay.image,
        origin: pivot,
        metersPerPixel: calibratedMetersPerPixel,
        sourceBytes: underlay.sourceBytes,
        contentType: underlay.contentType,
      );
      if (_background != null) {
        _background = _background!.copyWith(
          originX: pivot.x,
          originY: pivot.y,
          metersPerPixel: calibratedMetersPerPixel,
        );
      }
      _calibrationStart = null;
      _calibrationEnd = null;
      _viewport = null;
      _canvasSize = null;
      _stage = _drawingStageAfterCalibration;
    });
  }

  _FloorPlanStage get _drawingStageAfterCalibration =>
      _plan.lot == null && _plan.rooms.isEmpty
      ? _FloorPlanStage.lot
      : _FloorPlanStage.rooms;

  void _onPolygonTap(Point2D point, {required bool lot}) {
    if (_draft.isNotEmpty &&
        (_viewport!.toCanvas(_draft.first) - _viewport!.toCanvas(point))
                .distance <=
            _hitRadius) {
      _finishPolygon(lot: lot);
      return;
    }
    setState(() {
      if (_draft.isEmpty) _draftIsLot = lot;
      _draft.add(point);
      _hoverPoint = null;
    });
  }

  void _updateHoverPoint(Offset position) {
    if (_draft.isEmpty ||
        _stage == _FloorPlanStage.calibrate ||
        _mode == _EditorMode.measure) {
      return;
    }
    final point = _toMeters(position);
    if (_hoverPoint?.x == point.x && _hoverPoint?.y == point.y) return;
    setState(() => _hoverPoint = point);
  }

  Future<void> _finishPolygon({required bool lot}) async {
    if (_draft.length < 3) {
      _showMessage('Desenhe pelo menos três pontos para fechar o contorno.');
      return;
    }
    final List<Point2D> vertices = List.of(_draft);
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) => _NameDialog(
        title: lot ? 'Nome do terreno' : 'Nome do cômodo',
        initialValue: lot ? 'Terreno' : 'Cômodo ${_plan.rooms.length + 1}',
      ),
    );
    if (!mounted || name == null) return;

    final Plan polygon = Plan(name: name, vertices: vertices);
    if (polygon.areaM2 <= 0.01) {
      _showMessage('O contorno precisa ter uma área válida.');
      return;
    }
    _pushUndo();
    setState(() {
      _plan = lot ? _plan.addLot(polygon) : _plan.addRoom(polygon);
      _draft.clear();
      _hoverPoint = null;
      _draftIsLot = false;
      _isDrawingRoom = false;
      _selectedRoom = lot ? null : _plan.rooms.length - 1;
      _selectedWall = null;
      if (lot) {
        _selectedLot = _plan.lots.length - 1;
        _stage = _FloorPlanStage.rooms;
      }
    });
  }

  void _selectAt(Offset position, Point2D point) {
    for (int room = _plan.rooms.length - 1; room >= 0; room--) {
      final Plan candidate = _plan.rooms[room];
      for (int wall = 0; wall < candidate.vertices.length; wall++) {
        if ((_viewport!.toCanvas(candidate.vertices[wall]) - position)
                .distance <=
            _hitRadius) {
          setState(() {
            _selectedLot = null;
            _selectedRoom = room;
            _selectedWall = null;
            _selectedVertex = wall;
          });
          return;
        }
        final Offset a = _viewport!.toCanvas(candidate.vertices[wall]);
        final Offset b = _viewport!.toCanvas(
          candidate.vertices[(wall + 1) % candidate.vertices.length],
        );
        if (_distanceToSegment(position, a, b) <= 16) {
          setState(() {
            _selectedLot = null;
            _selectedRoom = room;
            _selectedWall = wall;
            _selectedVertex = null;
          });
          return;
        }
      }
      if (candidate.containsPoint(point)) {
        setState(() {
          _selectedLot = null;
          _selectedRoom = room;
          _selectedWall = null;
          _selectedVertex = null;
        });
        return;
      }
    }
    for (int lotIndex = _plan.lots.length - 1; lotIndex >= 0; lotIndex--) {
      if (_plan.lots[lotIndex].containsPoint(point)) {
        setState(() {
          _selectedLot = lotIndex;
          _selectedRoom = null;
          _selectedWall = null;
          _selectedVertex = null;
        });
        return;
      }
    }
    setState(() {
      _selectedLot = null;
      _selectedRoom = null;
      _selectedWall = null;
      _selectedVertex = null;
    });
  }

  double _distanceToSegment(Offset point, Offset start, Offset end) {
    final Offset segment = end - start;
    final double lengthSquared = segment.distanceSquared;
    if (lengthSquared == 0) return (point - start).distance;
    final Offset fromStart = point - start;
    final double t =
        (fromStart.dx * segment.dx + fromStart.dy * segment.dy) / lengthSquared;
    final Offset closest = start + segment * t.clamp(0.0, 1.0).toDouble();
    return (point - closest).distance;
  }

  void _onPanStart(DragStartDetails details) {
    if (_stage != _FloorPlanStage.rooms || _mode != _EditorMode.select) return;
    final int? roomIndex = _selectedRoom;
    final int? lotIndex = roomIndex == null ? _selectedLot : null;
    if (roomIndex == null && lotIndex == null) return;
    final Offset position = details.localPosition;
    final Plan selected = roomIndex != null
        ? _plan.rooms[roomIndex]
        : _plan.lots[lotIndex!];
    final int? selectedWall = roomIndex == null ? null : _selectedWall;
    if (selectedWall != null && selectedWall < selected.vertices.length) {
      final start = selected.vertices[selectedWall];
      final end =
          selected.vertices[(selectedWall + 1) % selected.vertices.length];
      final a = _viewport!.toCanvas(start);
      final b = _viewport!.toCanvas(end);
      if (_distanceToSegment(position, a, b) <= 22) {
        final starts = <VertexRef, Point2D>{};
        final startRefs = _plan.roomVerticesAt(start);
        final endRefs = _plan.roomVerticesAt(end);
        for (final ref
            in startRefs.isEmpty
                ? [VertexRef(roomIndex!, selectedWall)]
                : startRefs) {
          starts[ref] = start;
        }
        final endIndex = (selectedWall + 1) % selected.vertices.length;
        for (final ref
            in endRefs.isEmpty ? [VertexRef(roomIndex!, endIndex)] : endRefs) {
          starts[ref] = end;
        }
        _movingWallStartPoints = starts;
        _wallDragStartCanvas = position;
        _pushUndo();
        return;
      }
    }
    for (int index = 0; index < selected.vertices.length; index++) {
      if ((_viewport!.toCanvas(selected.vertices[index]) - position).distance <=
          _hitRadius) {
        final Point2D point = selected.vertices[index];
        final List<VertexRef> refs = roomIndex != null
            ? _plan.roomVerticesAt(point)
            : _plan.lotVerticesAt(point);
        _draggedRefs = refs.isNotEmpty
            ? refs
            : [
                roomIndex != null
                    ? VertexRef(roomIndex, index)
                    : VertexRef.lot(lotIndex!, index),
              ];
        _dragStart = point;
        _pushUndo();
        return;
      }
    }
  }

  void _onPanUpdate(DragUpdateDetails details) {
    final wallStarts = _movingWallStartPoints;
    final wallDragStart = _wallDragStartCanvas;
    if (wallStarts != null && wallDragStart != null) {
      final delta = (details.localPosition - wallDragStart) / _viewport!.scale;
      final refs = wallStarts.keys.toList();
      var updated = _plan;
      for (final entry in wallStarts.entries) {
        final target = _snapMovedVertex(
          Point2D(entry.value.x + delta.dx, entry.value.y + delta.dy),
          refs,
        );
        updated = updated.moveVertices([entry.key], target);
      }
      setState(() => _plan = updated);
      return;
    }
    final List<VertexRef>? refs = _draggedRefs;
    final Point2D? start = _dragStart;
    if (refs == null || start == null) return;
    final Point2D target = _snapMovedVertex(
      _toMeters(_viewport!.toCanvas(start) + details.delta),
      refs,
    );
    setState(() => _plan = _plan.moveVertices(refs, target));
  }

  Point2D _snapMovedVertex(Point2D target, List<VertexRef> movingRefs) {
    final viewport = _viewport;
    if (viewport == null) return target;
    final gridPoint = target.snapTo(_snapStepM);
    final movingKeys = movingRefs
        .map((ref) => '${ref.owner}:${ref.index}')
        .toSet();
    final toleranceM = 18 / viewport.scale;
    Point2D? closest;
    var closestDistance = toleranceM;
    for (var roomIndex = 0; roomIndex < _plan.rooms.length; roomIndex++) {
      final room = _plan.rooms[roomIndex];
      for (
        var vertexIndex = 0;
        vertexIndex < room.vertices.length;
        vertexIndex++
      ) {
        if (movingKeys.contains('$roomIndex:$vertexIndex')) continue;
        final point = room.vertices[vertexIndex];
        final distance = point.distanceTo(gridPoint);
        if (distance <= closestDistance) {
          closest = point;
          closestDistance = distance;
        }
      }
    }
    if (closest != null) return closest;

    // Alinha um eixo ao vértice mais próximo quando o cursor quase coincide.
    Point2D aligned = gridPoint;
    var axisDistance = toleranceM;
    for (final point in _plan.allVertices) {
      final dx = (point.x - gridPoint.x).abs();
      final dy = (point.y - gridPoint.y).abs();
      if (dx < axisDistance && dx <= dy) {
        axisDistance = dx;
        aligned = Point2D(point.x, gridPoint.y);
      }
      if (dy < axisDistance && dy < dx) {
        axisDistance = dy;
        aligned = Point2D(gridPoint.x, point.y);
      }
    }
    return aligned;
  }

  void _onPanEnd(DragEndDetails details) {
    _draggedRefs = null;
    _dragStart = null;
    _movingWallStartPoints = null;
    _wallDragStartCanvas = null;
  }

  Future<void> _editSelectedWall() async {
    final int? roomIndex = _selectedRoom;
    final int? wallIndex = _selectedWall;
    if (roomIndex == null || wallIndex == null) return;
    final Plan room = _plan.rooms[roomIndex];
    final double? length = await showDialog<double>(
      context: context,
      builder: (_) => _NumberDialog(
        title: 'Comprimento da parede',
        label: 'Nova medida',
        suffix: 'm',
        initialValue: room.walls[wallIndex].lengthM,
      ),
    );
    if (!mounted || length == null) return;
    _pushUndo();
    setState(() {
      _plan = _plan.setRoomWallLength(roomIndex, wallIndex, length);
      _viewport = null;
      _canvasSize = null;
    });
  }

  void _insertSelectedCorner() {
    final int? roomIndex = _selectedRoom;
    final int? wallIndex = _selectedWall;
    if (roomIndex == null || wallIndex == null) return;
    final Plan room = _plan.rooms[roomIndex];
    final Point2D start = room.vertices[wallIndex];
    final Point2D end = room.vertices[(wallIndex + 1) % room.vertices.length];
    _pushUndo();
    setState(() {
      _plan = _plan.replaceRoom(
        roomIndex,
        room.insertVertexOnWall(
          wallIndex,
          Point2D((start.x + end.x) / 2, (start.y + end.y) / 2),
        ),
      );
      _selectedVertex = wallIndex + 1;
      _selectedWall = null;
    });
  }

  void _removeSelectedCorner() {
    final int? roomIndex = _selectedRoom;
    final int? vertexIndex = _selectedVertex;
    if (roomIndex == null || vertexIndex == null) return;
    if (_plan.rooms[roomIndex].vertices.length <= 3) {
      _showMessage('Um cômodo precisa de pelo menos três cantos.');
      return;
    }
    final Point2D point = _plan.rooms[roomIndex].vertices[vertexIndex];
    if (_plan.roomVerticesAt(point).length > 1) {
      _showMessage('Não é possível remover um canto compartilhado.');
      return;
    }
    _pushUndo();
    setState(() {
      _plan = _plan.replaceRoom(
        roomIndex,
        _plan.rooms[roomIndex].removeVertex(vertexIndex),
      );
      _selectedVertex = null;
    });
  }

  Future<void> _renameSelectedRoom() async {
    final int? index = _selectedRoom;
    if (index == null) return;
    final Plan room = _plan.rooms[index];
    final String? name = await showDialog<String>(
      context: context,
      builder: (_) =>
          _NameDialog(title: 'Renomear cômodo', initialValue: room.name),
    );
    if (!mounted || name == null) return;
    _pushUndo();
    setState(() => _plan = _plan.replaceRoom(index, room.copyWith(name: name)));
  }

  void _removeSelectedRoom() {
    final int? index = _selectedRoom;
    if (index == null) return;
    _pushUndo();
    setState(() {
      _plan = _plan.removeRoom(index);
      _selectedRoom = null;
      _selectedWall = null;
    });
  }

  void _startDrawingRoom() {
    setState(() {
      _stage = _FloorPlanStage.rooms;
      _draftIsLot = false;
      _isDrawingRoom = true;
      _draft.clear();
      _hoverPoint = null;
      _selectedRoom = null;
      _selectedWall = null;
    });
  }

  void _startDrawingLot() {
    setState(() {
      _stage = _FloorPlanStage.lot;
      _draftIsLot = true;
      _isDrawingRoom = false;
      _draft.clear();
      _hoverPoint = null;
      _selectedLot = null;
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _openAnalysis() async {
    if (_plan.rooms.isEmpty) {
      _showMessage('Adicione ao menos um cômodo para continuar.');
      return;
    }
    if (_plan.lots.isEmpty) {
      _showMessage('Desenhe o terreno antes de analisar.');
      return;
    }
    final FloorPlanSiteAnalysis analysis = FloorPlanSiteAnalysis.fromFloorPlan(
      _plan,
      lotIndex: _selectedLot ?? 0,
    );
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SiteFormPage(
          plan: analysis.building,
          floorPlan: _plan,
          initialSite: _analysis?.site ?? analysis.site,
          initialSettings: _analysis?.settings,
          onAnalysisChanged: _onAnalysisChanged,
        ),
      ),
    );
  }

  void _onAnalysisChanged(AnalysisInput analysis) {
    setState(() => _analysis = analysis);
    final id = _projectId;
    if (id != null) _store.saveAnalysis(id, analysis).catchError((_) {});
  }

  BackgroundInfo? _backgroundForSave() {
    final underlay = _underlay;
    final background = _background;
    if (underlay == null || background == null) return background;
    return background.copyWith(
      originX: underlay.origin.x,
      originY: underlay.origin.y,
      metersPerPixel: underlay.metersPerPixel,
    );
  }

  Future<void> _saveProject() async {
    if (_isSaving || _plan.rooms.isEmpty) return;
    FloorPlan plan = _plan;
    if (_projectId == null) {
      final String? name = await showDialog<String>(
        context: context,
        builder: (_) =>
            _NameDialog(title: 'Salvar projeto', initialValue: _plan.name),
      );
      if (!mounted || name == null) return;
      if (name.length > 120) {
        _showMessage('O nome pode ter no máximo 120 caracteres.');
        return;
      }
      plan = _plan.withName(name);
    }
    setState(() => _isSaving = true);
    try {
      final saved = await _store.save(
        projectId: _projectId,
        floorPlan: plan,
        background: _backgroundForSave(),
        pendingBackground: _pendingBackground,
        analysis: _analysis,
        widthM: widget.roomWidthM,
        lengthM: widget.roomLengthM,
        heightM: widget.roomHeightM,
        dimensionsSource: widget.dimensionsSource,
        sourceExtraction: widget.sourceExtraction,
      );
      if (!mounted) return;
      setState(() {
        _projectId = saved.id;
        _plan = plan;
        _background = saved.document.background;
        _isSaving = false;
        if (!saved.backgroundUploadFailed) _pendingBackground = null;
      });
      _showMessage(
        saved.backgroundUploadFailed
            ? 'Projeto salvo, mas a imagem não foi enviada. Toque em salvar para tentar novamente.'
            : 'Projeto salvo!',
      );
    } on PostgrestException {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage(
        'Não foi possível salvar. Verifique sua conexão e tente novamente.',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      _showMessage('Não foi possível salvar o projeto.');
    }
  }

  Future<void> _useCalibrationWithoutScale() async {
    if (_underlay == null) return;
    setState(() {
      _stage = _drawingStageAfterCalibration;
      _calibrationStart = null;
      _calibrationEnd = null;
    });
  }

  Widget _buildToolButton({
    required IconData icon,
    required String label,
    required VoidCallback onPressed,
    bool selected = false,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: OutlinedButton.icon(
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          label: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
          style: OutlinedButton.styleFrom(
            backgroundColor: selected ? AppColors.highlight : null,
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_plan.name),
        actions: [
          IconButton(
            tooltip: 'Ver desenho técnico',
            onPressed: _plan.hasRooms ? _openBlueprint : null,
            icon: const Icon(Icons.architecture_outlined),
          ),
          IconButton(
            tooltip: 'Desfazer',
            onPressed: _undoStack.isEmpty ? null : _undo,
            icon: const Icon(Icons.undo),
          ),
          IconButton(
            tooltip: 'Refazer',
            onPressed: _redoStack.isEmpty ? null : _redo,
            icon: const Icon(Icons.redo),
          ),
          if (widget.projectRepository != null || _projectId != null)
            IconButton(
              tooltip: 'Salvar projeto',
              onPressed: _isSaving ? null : _saveProject,
              icon: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.save_outlined),
            ),
        ],
      ),
      body: Column(
        children: [
          _buildInstruction(),
          if (_underlay != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  const Text('Fundo'),
                  Expanded(
                    child: Slider(
                      min: 0.15,
                      max: 1,
                      value: _underlayOpacity,
                      onChanged: (value) => setState(() {
                        _underlayOpacity = value;
                        _background = _background?.copyWith(opacity: value);
                      }),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final Size size = constraints.biggest;
                if (_viewport == null || _canvasSize != size) {
                  _canvasSize = size;
                  _viewport = _fitViewport(size);
                }
                return Listener(
                  onPointerMove: (event) =>
                      _updateHoverPoint(event.localPosition),
                  child: MouseRegion(
                    onHover: (event) => _updateHoverPoint(event.localPosition),
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (details) => _onTap(details.localPosition),
                      onPanStart: _onPanStart,
                      onPanUpdate: _onPanUpdate,
                      onPanEnd: _onPanEnd,
                      child: CustomPaint(
                        size: size,
                        painter: FloorPlanPainter(
                          plan: _plan,
                          viewport: _viewport!,
                          underlay: _underlay,
                          underlayOpacity: _underlayOpacity,
                          selectedRoom: _selectedRoom,
                          selectedWall: _selectedWall,
                          selectedLot: _selectedLot,
                          draggedPoint: _dragStart,
                          draft: _draft,
                          draftIsLot: _draftIsLot,
                          hoverPoint: _hoverPoint,
                          measureStart: _measureStart,
                          measureEnd: _measureEnd,
                          calibrateStart: _calibrationStart,
                          calibrateEnd: _calibrationEnd,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          _buildControls(),
        ],
      ),
    );
  }

  void _openBlueprint() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlueprintPreviewPage(
          data: FloorPlanData(plan: _plan.withLot(null)),
          title: _plan.name,
        ),
      ),
    );
  }

  Widget _buildInstruction() {
    final String instruction = switch (_stage) {
      _FloorPlanStage.calibrate => 'Toque em dois pontos conhecidos da planta.',
      _FloorPlanStage.lot =>
        _draft.isEmpty
            ? 'Toque nos cantos para desenhar um terreno; toque no primeiro para fechar.'
            : 'Continue tocando nos cantos do terreno e feche no primeiro ponto.',
      _FloorPlanStage.rooms =>
        _draft.isNotEmpty
            ? 'Marque os cantos do cômodo e toque no primeiro para fechar.'
            : _selectedLot != null
            ? 'Terreno ${_selectedLot! + 1} selecionado • Adicione um cômodo ou selecione um existente.'
            : 'Selecione um cômodo ou terreno, ou toque em "Adicionar cômodo".',
    };
    final double? segmentM = _draftCurrentSegmentM();
    final double perimeterM = _draftPerimeterM();
    final double? areaM2 = _draftAreaM2();
    return Container(
      width: double.infinity,
      color: AppColors.highlight,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            instruction,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          if (_draft.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                if (segmentM != null)
                  Text(
                    'Trecho atual: ${formatDecimal(segmentM)} m',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                Text(
                  'Perímetro: ${formatDecimal(perimeterM)} m',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (areaM2 != null)
                  Text(
                    'Área: ${formatDecimal(areaM2)} m²',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  List<Point2D> get _draftPreviewPoints => [
    ..._draft,
    if (_hoverPoint != null && _draft.isNotEmpty) _hoverPoint!,
  ];

  double _draftPerimeterM() {
    final points = _draftPreviewPoints;
    var total = 0.0;
    for (var index = 0; index < points.length - 1; index++) {
      total += points[index].distanceTo(points[index + 1]);
    }
    return total;
  }

  double? _draftCurrentSegmentM() {
    if (_draft.isEmpty) return null;
    if (_hoverPoint != null) return _draft.last.distanceTo(_hoverPoint!);
    if (_draft.length >= 2) {
      return _draft[_draft.length - 2].distanceTo(_draft.last);
    }
    return null;
  }

  double? _draftAreaM2() {
    final points = _draftPreviewPoints;
    if (points.length < 3) return null;
    var twiceArea = 0.0;
    for (var index = 0; index < points.length; index++) {
      final a = points[index];
      final b = points[(index + 1) % points.length];
      twiceArea += a.x * b.y - b.x * a.y;
    }
    return twiceArea.abs() / 2;
  }

  Widget _buildControls() {
    final int? room = _selectedRoom;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 8, 8, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_stage == _FloorPlanStage.calibrate)
              Row(
                children: [
                  _buildToolButton(
                    icon: Icons.skip_next,
                    label: 'Pular escala',
                    onPressed: _useCalibrationWithoutScale,
                  ),
                  _buildToolButton(
                    icon: Icons.restart_alt,
                    label: 'Reiniciar pontos',
                    onPressed: () => setState(() {
                      _calibrationStart = null;
                      _calibrationEnd = null;
                    }),
                  ),
                ],
              )
            else if (_draft.isNotEmpty)
              Row(
                children: [
                  _buildToolButton(
                    icon: Icons.check,
                    label: 'Fechar contorno',
                    onPressed: () => _finishPolygon(lot: _draftIsLot),
                  ),
                  _buildToolButton(
                    icon: Icons.backspace_outlined,
                    label: 'Desfazer ponto',
                    onPressed: () => setState(() => _draft.removeLast()),
                  ),
                  _buildToolButton(
                    icon: Icons.close,
                    label: 'Cancelar',
                    onPressed: () => setState(() {
                      _draft.clear();
                      _hoverPoint = null;
                      _draftIsLot = false;
                      _isDrawingRoom = false;
                    }),
                  ),
                ],
              )
            else ...[
              Row(
                children: [
                  _buildToolButton(
                    icon: Icons.landscape_outlined,
                    label: 'Terreno',
                    selected: _stage == _FloorPlanStage.lot,
                    onPressed: _startDrawingLot,
                  ),
                  _buildToolButton(
                    icon: Icons.add_home_work_outlined,
                    label: 'Adicionar cômodo',
                    onPressed: _startDrawingRoom,
                  ),
                  _buildToolButton(
                    icon: Icons.straighten,
                    label: 'Medir',
                    selected: _mode == _EditorMode.measure,
                    onPressed: () => setState(() {
                      _mode = _mode == _EditorMode.measure
                          ? _EditorMode.select
                          : _EditorMode.measure;
                      _measureStart = null;
                      _measureEnd = null;
                    }),
                  ),
                ],
              ),
              if (room != null)
                Row(
                  children: [
                    _buildToolButton(
                      icon: Icons.edit_outlined,
                      label: 'Renomear',
                      onPressed: _renameSelectedRoom,
                    ),
                    _buildToolButton(
                      icon: Icons.straighten,
                      label: 'Editar parede',
                      onPressed: _selectedWall == null
                          ? () => _showMessage(
                              'Toque em uma parede para selecioná-la.',
                            )
                          : _editSelectedWall,
                    ),
                    _buildToolButton(
                      icon: Icons.add_location_alt_outlined,
                      label: 'Adicionar canto',
                      onPressed: _selectedWall == null
                          ? () => _showMessage(
                              'Toque em uma parede para selecionar onde '
                              'adicionar o canto.',
                            )
                          : _insertSelectedCorner,
                    ),
                    _buildToolButton(
                      icon: Icons.remove_circle_outline,
                      label: 'Remover canto',
                      onPressed: _selectedVertex == null
                          ? () => _showMessage(
                              'Toque em um canto para selecioná-lo.',
                            )
                          : _removeSelectedCorner,
                    ),
                  ],
                ),
              if (room != null)
                Row(
                  children: [
                    _buildToolButton(
                      icon: Icons.delete_outline,
                      label: 'Remover cômodo',
                      onPressed: _removeSelectedRoom,
                    ),
                  ],
                ),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${_plan.rooms.length} cômodo(s) • '
                      '${formatDecimal(_plan.builtAreaM2)} m² construídos',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  FilledButton(
                    onPressed: _openAnalysis,
                    child: const Text('Analisar'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _NameDialog extends StatefulWidget {
  final String title;
  final String initialValue;

  const _NameDialog({required this.title, required this.initialValue});

  @override
  State<_NameDialog> createState() => _NameDialogState();
}

class _NameDialogState extends State<_NameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: const InputDecoration(labelText: 'Nome'),
        maxLength: 120,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final String value = _controller.text.trim();
            if (value.isNotEmpty) Navigator.pop(context, value);
          },
          child: const Text('Salvar'),
        ),
      ],
    );
  }
}

class _NumberDialog extends StatefulWidget {
  final String title;
  final String label;
  final String suffix;
  final double? initialValue;

  const _NumberDialog({
    required this.title,
    required this.label,
    required this.suffix,
    this.initialValue,
  });

  @override
  State<_NumberDialog> createState() => _NumberDialogState();
}

class _NumberDialogState extends State<_NumberDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue == null
        ? ''
        : formatDecimal(widget.initialValue!),
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: widget.label,
          suffixText: widget.suffix,
          errorText: _error,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: () {
            final double? value = double.tryParse(
              _controller.text.trim().replaceAll(',', '.'),
            );
            if (value == null || !value.isFinite || value <= 0) {
              setState(() => _error = 'Informe um valor maior que zero.');
              return;
            }
            Navigator.pop(context, value);
          },
          child: const Text('Confirmar'),
        ),
      ],
    );
  }
}
