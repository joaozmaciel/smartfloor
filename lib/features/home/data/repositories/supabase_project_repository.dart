import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/entities/project.dart';
import '../../domain/repositories/project_repository.dart';

class SupabaseProjectRepository implements ProjectRepository {
  SupabaseProjectRepository({SupabaseClient? client})
    : _client = client ?? Supabase.instance.client;

  final SupabaseClient _client;

  String get _userId {
    final user = _client.auth.currentUser;
    if (user == null) {
      throw StateError('Login required to access projects.');
    }
    return user.id;
  }

  @override
  Future<List<Project>> getProjects() async {
    late final List<dynamic> rows;
    try {
      rows = await _client
          .from('projects')
          .select(
            'id, name, area_m2, width_m, length_m, height_m, dimensions_source, created_at, background_path',
          )
          .eq('user_id', _userId)
          .order('created_at', ascending: false);
    } on PostgrestException catch (error) {
      if (!_isMissingDimensionsColumn(error)) rethrow;
      rows = await _client
          .from('projects')
          .select('id, name, area_m2, created_at, background_path, data')
          .eq('user_id', _userId)
          .order('created_at', ascending: false);
    }

    return rows
        .map((row) => Project.fromJson(Map<String, dynamic>.from(row as Map)))
        .toList();
  }

  @override
  Future<Project> createProject({
    required String name,
    required double areaM2,
    double? widthM,
    double? lengthM,
    double? heightM,
    String dimensionsSource = 'manual',
  }) async {
    final values = <String, dynamic>{
      'user_id': _userId,
      'name': name,
      'area_m2': areaM2,
      'width_m': widthM,
      'length_m': lengthM,
      'height_m': heightM,
      'dimensions_source': dimensionsSource,
    };
    late final Map<String, dynamic> row;
    try {
      row = await _insertProject(values, includeDimensions: true);
    } on PostgrestException catch (error) {
      if (!_isMissingDimensionsColumn(error)) rethrow;
      values
        ..remove('width_m')
        ..remove('length_m')
        ..remove('height_m')
        ..remove('dimensions_source');
      row = await _insertProject(values, includeDimensions: false);
    }
    return Project.fromJson(row);
  }

  Future<Map<String, dynamic>> _insertProject(
    Map<String, dynamic> values, {
    required bool includeDimensions,
  }) => _client
      .from('projects')
      .insert(values)
      .select(
        includeDimensions
            ? 'id, name, area_m2, width_m, length_m, height_m, dimensions_source, created_at, background_path'
            : 'id, name, area_m2, created_at, background_path',
      )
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
}
