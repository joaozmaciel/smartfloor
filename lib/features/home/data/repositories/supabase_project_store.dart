import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../plan/domain/entities/floor_plan.dart';
import '../../../plan/domain/entities/floor_plan_extraction.dart';
import '../../../rules/domain/entities/analysis_input.dart';
import '../../domain/entities/project_document.dart';
import '../../domain/repositories/project_store.dart';
import '../project_document_mapper.dart';

class SupabaseProjectStore implements ProjectStore {
  SupabaseProjectStore({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;
  static const String _table = 'projects';
  static const String _bucket = 'project-backgrounds';

  String get _userId {
    final id = _client.auth.currentUser?.id;
    if (id == null) throw StateError('Faça login para salvar projetos.');
    return id;
  }

  @override
  Future<SavedProject> load(String projectId) async {
    _userId;
    late final Map<String, dynamic> row;
    try {
      row = await _client
          .from(_table)
          .select(
            'id, name, data, width_m, length_m, height_m, dimensions_source',
          )
          .eq('id', projectId)
          .single();
    } on PostgrestException catch (error) {
      if (!_isMissingDimensionsColumn(error)) rethrow;
      row = await _client
          .from(_table)
          .select('id, name, data')
          .eq('id', projectId)
          .single();
    }
    final name = row['name'] as String;
    final raw = row['data'];
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    final document = data.isEmpty
        ? ProjectDocument(floorPlan: FloorPlan(name: name))
        : ProjectDocumentMapper.fromJson(data);
    final completeDocument = ProjectDocument(
      floorPlan: document.floorPlan,
      background: document.background,
      analysis: document.analysis,
      sourceExtraction: document.sourceExtraction,
      widthM: (row['width_m'] as num?)?.toDouble() ?? document.widthM,
      lengthM: (row['length_m'] as num?)?.toDouble() ?? document.lengthM,
      heightM: (row['height_m'] as num?)?.toDouble() ?? document.heightM,
      dimensionsSource:
          row['dimensions_source'] as String? ?? document.dimensionsSource,
    );
    return SavedProject(
      id: row['id'] as String,
      name: name,
      document: completeDocument,
    );
  }

  @override
  Future<SavedProject> save({
    String? projectId,
    required FloorPlan floorPlan,
    BackgroundInfo? background,
    BackgroundUpload? pendingBackground,
    AnalysisInput? analysis,
    double? widthM,
    double? lengthM,
    double? heightM,
    String dimensionsSource = 'manual',
    FloorPlanExtraction? sourceExtraction,
  }) async {
    final userId = _userId;
    ProjectDocument document = ProjectDocument(
      floorPlan: floorPlan,
      background: background,
      analysis: analysis,
      widthM: widthM,
      lengthM: lengthM,
      heightM: heightM,
      dimensionsSource: dimensionsSource,
      sourceExtraction: sourceExtraction,
    );
    String id = await _writeRow(projectId, floorPlan, document);
    bool uploadFailed = false;
    if (pendingBackground != null && background != null) {
      final path = '$userId/$id/background';
      try {
        await _client.storage
            .from(_bucket)
            .uploadBinary(
              path,
              pendingBackground.bytes,
              fileOptions: FileOptions(
                contentType: pendingBackground.contentType,
                upsert: true,
              ),
            );
        document = ProjectDocument(
          floorPlan: floorPlan,
          background: background.copyWith(storagePath: path),
          analysis: analysis,
          widthM: widthM,
          lengthM: lengthM,
          heightM: heightM,
          dimensionsSource: dimensionsSource,
          sourceExtraction: sourceExtraction,
        );
        id = await _writeRow(id, floorPlan, document);
      } catch (_) {
        uploadFailed = true;
      }
    }
    return SavedProject(
      id: id,
      name: floorPlan.name,
      document: document,
      backgroundUploadFailed: uploadFailed,
    );
  }

  Future<String> _writeRow(
    String? id,
    FloorPlan floorPlan,
    ProjectDocument document,
  ) async {
    final values = <String, dynamic>{
      // Informe o dono também no insert; não dependa de um default de migração.
      'user_id': _userId,
      'name': floorPlan.name,
      'area_m2': floorPlan.builtAreaM2,
      'width_m': document.widthM,
      'length_m': document.lengthM,
      'height_m': document.heightM,
      'dimensions_source': document.dimensionsSource,
      'lot_area_m2': floorPlan.lots.isEmpty
          ? null
          : floorPlan.lots.fold(0.0, (total, lot) => total + lot.areaM2),
      'room_count': floorPlan.rooms.length,
      'background_path': document.background?.storagePath,
      'data': ProjectDocumentMapper.toJson(document),
    };
    late final Map<String, dynamic> row;
    try {
      row = await _writeValues(id, values);
    } on PostgrestException catch (error) {
      if (!_isMissingDimensionsColumn(error)) rethrow;
      // A migração das colunas dimensionais pode ainda não ter sido aplicada.
      // As medidas já estão no JSON `data`, por isso o projeto continua salvável.
      final compatibleValues = Map<String, dynamic>.of(values)
        ..remove('width_m')
        ..remove('length_m')
        ..remove('height_m')
        ..remove('dimensions_source');
      row = await _writeValues(id, compatibleValues);
    }
    return row['id'] as String;
  }

  Future<Map<String, dynamic>> _writeValues(
    String? id,
    Map<String, dynamic> values,
  ) async => id == null
      ? await _client.from(_table).insert(values).select('id').single()
      : await _client
            .from(_table)
            .update(values)
            .eq('id', id)
            .select('id')
            .single();

  bool _isMissingDimensionsColumn(PostgrestException error) {
    final message = error.message.toLowerCase();
    final mentionsDimension =
        message.contains('width_m') ||
        message.contains('length_m') ||
        message.contains('height_m') ||
        message.contains('dimensions_source');
    return mentionsDimension &&
        (error.code == '42703' ||
            error.code == 'PGRST204' ||
            message.contains('column'));
  }

  @override
  Future<void> saveAnalysis(String projectId, AnalysisInput analysis) async {
    _userId;
    final row = await _client
        .from(_table)
        .select('data')
        .eq('id', projectId)
        .single();
    final raw = row['data'];
    final data = raw is Map
        ? Map<String, dynamic>.from(raw)
        : <String, dynamic>{};
    if (data.isEmpty) {
      throw StateError('Salve o projeto antes de guardar a análise.');
    }
    data['analysis'] = ProjectDocumentMapper.analysisToJson(analysis);
    await _client.from(_table).update({'data': data}).eq('id', projectId);
  }

  @override
  Future<Uint8List> downloadBackground(String storagePath) =>
      _client.storage.from(_bucket).download(storagePath);

  @override
  Future<void> delete(String projectId) async {
    _userId;
    final row = await _client
        .from(_table)
        .select('background_path')
        .eq('id', projectId)
        .maybeSingle();
    final path = row?['background_path'] as String?;
    if (path != null) await _client.storage.from(_bucket).remove([path]);
    await _client.from(_table).delete().eq('id', projectId);
  }
}
