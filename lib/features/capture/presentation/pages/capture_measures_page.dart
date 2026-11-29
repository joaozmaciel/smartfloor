import 'dart:io';
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/formatters.dart';
import '../../domain/entities/ar_room_measurements.dart';
import '../../data/ar_measurement_controller.dart';
import '../../../home/domain/repositories/project_repository.dart';
import '../../../plan/domain/entities/floor_plan.dart';
import '../../../plan/domain/entities/floor_plan_extraction.dart';
import '../../../plan/domain/entities/plan.dart';
import '../../../plan/domain/repositories/floor_plan_extractor.dart';
import '../../../plan/presentation/pages/floor_plan_editor_page.dart';
import '../../domain/entities/captured_input.dart';
import '../../domain/entities/capture_mode.dart';
import '../widgets/capture_step_indicator.dart';
import 'guided_ar_scan_page.dart';
import '../../domain/entities/room_estimate.dart';
import '../../domain/repositories/room_estimator.dart';
import '../../data/repositories/supabase_room_estimator.dart';
import '../../data/room_image_preparer.dart';
import '../../../plan/data/plan_extraction_image_preparer.dart';
import '../../../plan/data/repositories/supabase_floor_plan_extractor.dart';

/// Etapa 3 do fluxo: o usuário informa as medidas do ambiente.
class CaptureMeasuresPage extends StatefulWidget {
  final CapturedInput input;
  final ProjectRepository? projectRepository;
  final ArMeasurementController? arMeasurementController;
  final bool autoEstimate;
  final RoomEstimator? roomEstimator;
  final ArRoomMeasurements? initialMeasurements;
  final String initialDimensionsSource;
  final bool autoExtractPlan;
  final FloorPlanExtractor? floorPlanExtractor;

  const CaptureMeasuresPage({
    super.key,
    required this.input,
    this.projectRepository,
    this.arMeasurementController,
    this.autoEstimate = false,
    this.roomEstimator,
    this.initialMeasurements,
    this.initialDimensionsSource = 'manual',
    this.autoExtractPlan = false,
    this.floorPlanExtractor,
  });

  @override
  State<CaptureMeasuresPage> createState() => _CaptureMeasuresPageState();
}

class _CaptureMeasuresPageState extends State<CaptureMeasuresPage> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _widthController = TextEditingController();
  final TextEditingController _lengthController = TextEditingController();
  final TextEditingController _heightController = TextEditingController();
  int _roomCount = 1;
  bool _isEstimating = false;
  String? _estimateMessage;
  List<String> _estimateReferences = const [];
  String? _dimensionsSource;
  int _estimateGeneration = 0;
  bool _estimatedFields = false;
  bool _isExtractingPlan = false;
  String? _extractionMessage;
  FloorPlanExtraction? _floorPlanExtraction;
  List<Plan>? _extractedRooms;

  bool get _hasImage => !widget.input.isPdf && widget.input.path.isNotEmpty;
  bool get _isImportedPlan => widget.input.mode == CaptureMode.imageOrPdf;

  @override
  void initState() {
    super.initState();
    _dimensionsSource = widget.initialDimensionsSource;
    final initial = widget.initialMeasurements;
    if (initial != null) {
      _widthController.text = formatDecimal(initial.widthM);
      _lengthController.text = formatDecimal(initial.lengthM);
      _heightController.text = formatDecimal(initial.heightM);
      _estimateMessage = 'Medidas por AR (aproximadas): confira e ajuste.';
      _estimatedFields = false;
    }
    if (widget.autoEstimate && _hasImage) unawaited(_estimateRoom());
    if (widget.autoExtractPlan && _isImportedPlan) unawaited(_extractPlan());
  }

  @override
  void dispose() {
    _nameController.dispose();
    _widthController.dispose();
    _lengthController.dispose();
    _heightController.dispose();
    super.dispose();
  }

  double? _parse(String? text) {
    if (text == null) return null;
    return double.tryParse(text.trim().replaceAll(',', '.'));
  }

  String? _validateMeasure(String? value) {
    final double? number = _parse(value);
    if (number == null) return 'Informe um número válido';
    if (number <= 0) return 'Deve ser maior que zero';
    if (number > 100) return 'Máximo de 100 m';
    return null;
  }

  String? _validateOptionalMeasure(String? value) {
    if (value == null || value.trim().isEmpty) return null;
    return _validateMeasure(value);
  }

  double? get _previewArea {
    final double? width = _parse(_widthController.text);
    final double? length = _parse(_lengthController.text);
    if (width == null || length == null || width <= 0 || length <= 0) {
      return null;
    }
    return width * length;
  }

  Future<void> _scanWithAr() async {
    final measurements = await Navigator.of(context).push<ArRoomMeasurements>(
      MaterialPageRoute(
        builder: (_) =>
            GuidedArScanPage(controller: widget.arMeasurementController),
      ),
    );
    if (!mounted || measurements == null) return;

    setState(() {
      _widthController.text = formatDecimal(measurements.widthM);
      _lengthController.text = formatDecimal(measurements.lengthM);
      _heightController.text = formatDecimal(measurements.heightM);
      _dimensionsSource = 'ar';
      _estimateMessage = 'Medidas por AR (aproximadas): confira e ajuste.';
      _estimateReferences = const [];
    });
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Medidas estimadas preenchidas. Você pode ajustá-las.'),
      ),
    );
  }

  Future<void> _estimateRoom() async {
    if (!_hasImage) return;
    final generation = ++_estimateGeneration;
    setState(() {
      _isEstimating = true;
      _estimateMessage = null;
    });
    try {
      final bytes = await File(widget.input.path).readAsBytes();
      final prepared = await prepareRoomImage(bytes);
      final estimate = await (widget.roomEstimator ?? SupabaseRoomEstimator())
          .estimate(imageBytes: prepared.bytes, mimeType: prepared.mimeType);
      if (!mounted || generation != _estimateGeneration) return;
      setState(() {
        _isEstimating = false;
        if (estimate.isReliableEnough) {
          if (_widthController.text.trim().isEmpty)
            _widthController.text = formatDecimal(estimate.widthM!);
          if (_lengthController.text.trim().isEmpty)
            _lengthController.text = formatDecimal(estimate.lengthM!);
          if (_heightController.text.trim().isEmpty && estimate.heightM != null)
            _heightController.text = formatDecimal(estimate.heightM!);
          if (_nameController.text.trim().isEmpty &&
              estimate.roomType?.isNotEmpty == true) {
            final type = estimate.roomType!;
            _nameController.text =
                '${type[0].toUpperCase()}${type.substring(1)}';
          }
          _dimensionsSource = 'ai_estimate';
          _estimatedFields = true;
          final level = estimate.confidence == EstimateConfidence.high
              ? 'alta'
              : 'média';
          _estimateMessage =
              'Estimativa por IA (confiança $level): confira com uma trena ou use o escaneamento AR.';
          _estimateReferences = estimate.references;
        } else {
          _dimensionsSource = 'manual';
          _estimateMessage =
              '${estimate.notes.isEmpty ? 'Não foi possível estimar as dimensões com segurança.' : estimate.notes} Fotografe do canto do cômodo mostrando o piso, duas paredes e uma porta ou móvel de tamanho conhecido.';
          _estimateReferences = const [];
        }
      });
    } on EstimateQuotaExceeded {
      if (!mounted || generation != _estimateGeneration) return;
      setState(() {
        _isEstimating = false;
        _estimateMessage = 'Você atingiu o limite diário de estimativas por IA. Use o escaneamento AR ou informe as medidas.';
      });
    } catch (_) {
      if (!mounted || generation != _estimateGeneration) return;
      setState(() {
        _isEstimating = false;
        _estimateMessage = 'Não foi possível estimar agora. Confira a conexão ou informe as medidas manualmente.';
      });
    }
  }

  void _cancelEstimate() {
    _estimateGeneration++;
    setState(() {
      _isEstimating = false;
      _estimateMessage =
          'Estimativa cancelada. Você pode informar as medidas manualmente.';
    });
  }

  void _markDimensionsEdited() {
    setState(() {
      if (_dimensionsSource == 'ai_estimate' || _dimensionsSource == 'ar') {
        _dimensionsSource = 'manual';
        _estimateMessage = 'Medidas ajustadas manualmente. Confira os valores antes de continuar.';
      }
    });
  }

  Future<void> _extractPlan() async {
    if (!_isImportedPlan || widget.input.path.isEmpty) return;
    setState(() {
      _isExtractingPlan = true;
      _extractionMessage = null;
    });
    try {
      final prepared = await preparePlanExtractionImage(
        path: widget.input.path,
        isPdf: widget.input.isPdf,
      );
      final extraction =
          await (widget.floorPlanExtractor ?? SupabaseFloorPlanExtractor())
              .extract(
                imageBytes: prepared.bytes,
                mimeType: prepared.mimeType,
                imageWidth: prepared.width,
                imageHeight: prepared.height,
              );
      if (!mounted) return;
      final rooms = extraction.toEditableRooms(fallbackName: 'Cômodo');
      setState(() {
        _isExtractingPlan = false;
        _floorPlanExtraction = extraction;
        _extractedRooms = rooms.isEmpty ? null : rooms;
        if (rooms.isEmpty) {
          _extractionMessage = extraction.limitations.isEmpty
              ? 'A IA não encontrou contornos de cômodos suficientes. Você pode desenhar a planta manualmente no editor.'
              : '${extraction.limitations.join(' ')} Você pode desenhar a planta manualmente no editor.';
        } else {
          final confidence = switch (extraction.confidence) {
            GeometryConfidence.high => 'alta',
            GeometryConfidence.medium => 'média',
            GeometryConfidence.low => 'baixa',
          };
          _extractionMessage =
              'Geometria sugerida pela IA (confiança $confidence): revise os vértices e calibre a escala no editor.${extraction.limitations.isEmpty ? '' : '\nLimitações: ${extraction.limitations.join(' ')}'}';
        }
      });
    } on FloorPlanExtractionQuotaExceeded {
      if (!mounted) return;
      setState(() {
        _isExtractingPlan = false;
        _extractionMessage = 'Limite diário de extrações atingido. Você pode traçar a planta manualmente.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isExtractingPlan = false;
        _extractionMessage = 'Não foi possível extrair a geometria. O arquivo continua disponível como fundo para desenho manual.';
      });
    }
  }

  void _onContinue() {
    if (!_formKey.currentState!.validate()) return;

    final String name = _nameController.text.trim();
    final hasExtractedRooms = _extractedRooms?.isNotEmpty == true;
    final pageWidthM = _parse(_widthController.text) ?? 20;
    final FloorPlan floorPlan = _isImportedPlan
        ? FloorPlan(
            name: name,
            rooms: hasExtractedRooms
                ? _floorPlanExtraction!.toEditableRooms(
                    fallbackName: 'Cômodo',
                    pageWidthM: pageWidthM,
                  )
                : const [],
          )
        : FloorPlan.fromRoomCount(
            name: name,
            widthM: _parse(_widthController.text)!,
            lengthM: _parse(_lengthController.text)!,
            roomCount: _roomCount,
          );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FloorPlanEditorPage(
          initialPlan: floorPlan,
          geometryMatchesUnderlay: hasExtractedRooms,
          underlayInitialWidthM: hasExtractedRooms ? pageWidthM : 20,
          sourceExtraction: _floorPlanExtraction,
          underlayPath: widget.input.path.isEmpty ? null : widget.input.path,
          underlayIsPdf: widget.input.isPdf,
          roomHeightM: _parse(_heightController.text),
          roomWidthM: _parse(_widthController.text),
          roomLengthM: _parse(_lengthController.text),
          dimensionsSource: _dimensionsSource ?? 'manual',
          projectRepository: widget.projectRepository,
          input: widget.input,
        ),
      ),
    );
  }

  InputDecoration _decoration(String label, {String? suffix, String? hint}) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      suffixText: suffix,
      filled: true,
      fillColor: Colors.white,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide.none,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final double? previewArea = _previewArea;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'SmartFloor',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          const CaptureStepIndicator(
            title: 'Capturar Ambiente',
            currentStep: 3,
            totalSteps: 4,
          ),
          const SizedBox(height: 24),
          Text(
            'Medidas do ambiente',
            style: textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _isImportedPlan
                ? 'A geometria será extraída do arquivo. As medidas são opcionais; calibre a escala no editor com uma distância conhecida.'
                : 'Meça com uma trena e informe em metros. Você poderá ajustar tudo no editor.',
            style: textTheme.bodyMedium?.copyWith(
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _scanWithAr,
            icon: const Icon(Icons.view_in_ar_outlined),
            label: const Text('Preencher com escaneamento AR'),
          ),
          const SizedBox(height: 12),
          _buildReferenceCard(textTheme),
          const SizedBox(height: 16),
          if (_isExtractingPlan) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Extraindo paredes e cômodos da planta…'),
          ],
          if (_extractionMessage != null) ...[
            Card(
              color: AppColors.highlight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(_extractionMessage!),
              ),
            ),
            if (_isImportedPlan)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _isExtractingPlan ? null : _extractPlan,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Extrair novamente'),
                ),
              ),
          ],
          if (_isEstimating) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Estimando as medidas pela foto…')),
                TextButton(
                  onPressed: _cancelEstimate,
                  child: const Text('Cancelar'),
                ),
              ],
            ),
          ],
          if (_estimateMessage != null) ...[
            Card(
              color: AppColors.highlight,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '$_estimateMessage${_estimateReferences.isEmpty ? '' : '\nReferências: ${_estimateReferences.join(', ')}'}',
                ),
              ),
            ),
            if (_hasImage)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _isEstimating ? null : _estimateRoom,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Estimar de novo'),
                ),
              ),
          ],
          Form(
            key: _formKey,
            child: Column(
              children: [
                TextFormField(
                  controller: _nameController,
                  decoration: _decoration(
                    'Nome do ambiente',
                    hint: 'Ex: Meio ambiente',
                  ),
                  textCapitalization: TextCapitalization.sentences,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'Informe um nome';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _widthController,
                  decoration: _decoration(
                    _isImportedPlan ? 'Largura da página/planta' : 'Largura',
                    suffix: _estimatedFields ? 'm · estimado' : 'm',
                    hint: _isImportedPlan
                        ? 'Opcional; ajuda na escala inicial'
                        : null,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => _markDimensionsEdited(),
                  validator: _isImportedPlan
                      ? _validateOptionalMeasure
                      : _validateMeasure,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _lengthController,
                  decoration: _decoration(
                    _isImportedPlan
                        ? 'Comprimento da página/planta'
                        : 'Comprimento',
                    suffix: _estimatedFields ? 'm · estimado' : 'm',
                    hint: _isImportedPlan ? 'Opcional' : null,
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => _markDimensionsEdited(),
                  validator: _isImportedPlan
                      ? _validateOptionalMeasure
                      : _validateMeasure,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _heightController,
                  decoration: _decoration(
                    'Altura',
                    suffix: _estimatedFields ? 'm · estimado' : 'm',
                    hint: 'Opcional',
                  ),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => _markDimensionsEdited(),
                  validator: _validateOptionalMeasure,
                ),
                const SizedBox(height: 12),
                if (!_isImportedPlan)
                  DropdownButtonFormField<int>(
                    value: _roomCount,
                    decoration: _decoration('Quantidade de cômodos'),
                    items: [
                      for (
                        int count = 1;
                        count <= FloorPlan.maxGeneratedRoomCount;
                        count++
                      )
                        DropdownMenuItem(
                          value: count,
                          child: Text(
                            '$count ${count == 1 ? 'cômodo' : 'cômodos'}',
                          ),
                        ),
                    ],
                    onChanged: (count) {
                      if (count != null) setState(() => _roomCount = count);
                    },
                  ),
                if (!_isImportedPlan) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Os cômodos serão distribuídos em uma grade inicial; '
                      'você poderá ajustar o desenho no editor.',
                      textAlign: TextAlign.left,
                      style: textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (previewArea != null) ...[
            Card(
              color: AppColors.highlight,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    const Icon(Icons.square_foot, color: AppColors.primary),
                    const SizedBox(width: 12),
                    Text(
                      'Área estimada: ${formatDecimal(previewArea)} m²',
                      style: textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],
          FilledButton(
            onPressed: _isExtractingPlan ? null : _onContinue,
            child: const Text('Continuar'),
          ),
        ],
      ),
    );
  }

  Widget _buildReferenceCard(TextTheme textTheme) {
    final CapturedInput input = widget.input;
    if (input.path.isEmpty) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 56,
                height: 56,
                child: input.isPdf
                    ? const ColoredBox(
                        color: AppColors.highlight,
                        child: Icon(
                          Icons.picture_as_pdf_outlined,
                          color: AppColors.primary,
                        ),
                      )
                    : Image.file(
                        File(input.path),
                        fit: BoxFit.cover,
                        cacheWidth: 200,
                        errorBuilder: (context, error, stackTrace) =>
                            const Icon(Icons.broken_image_outlined),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Arquivo de referência',
                    style: textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    input.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
