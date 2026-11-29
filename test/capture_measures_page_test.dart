import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfloor/features/capture/data/ar_measurement_controller.dart';
import 'package:smartfloor/features/capture/domain/entities/capture_mode.dart';
import 'package:smartfloor/features/capture/domain/entities/captured_input.dart';
import 'package:smartfloor/features/capture/domain/entities/room_estimate.dart';
import 'package:smartfloor/features/capture/domain/repositories/room_estimator.dart';
import 'package:smartfloor/features/capture/presentation/pages/capture_measures_page.dart';
import 'package:smartfloor/features/plan/presentation/pages/floor_plan_editor_page.dart';
import 'package:smartfloor/features/plan/presentation/widgets/floor_plan_painter.dart';

class _UnsupportedArMeasurementController implements ArMeasurementController {
  @override
  Stream<ArMeasurementEvent> get events => const Stream.empty();

  @override
  Future<String> checkAvailability() async => 'unsupported';

  @override
  Future<bool> requestCameraPermission() async => false;

  @override
  Future<bool> requestInstall() async => false;

  @override
  Future<void> start() async {}

  @override
  Future<void> capturePoint() async {}

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}
}

class _FakeEstimator implements RoomEstimator {
  _FakeEstimator(this.result, {this.error});
  final RoomEstimate result;
  final Object? error;
  int calls = 0;
  @override
  Future<RoomEstimate> estimate({
    required Uint8List imageBytes,
    required String mimeType,
  }) async {
    calls++;
    if (error != null) throw error!;
    return result;
  }
}

void main() {
  const input = CapturedInput(
    path: 'C:/planta.pdf',
    name: 'planta.pdf',
    mode: CaptureMode.camera,
  );

  testWidgets('shows area estimate and opens the plan editor', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: CaptureMeasuresPage(input: input)),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'Meio ambiente');
    await tester.enterText(find.byType(TextFormField).at(1), '3,5');
    await tester.enterText(find.byType(TextFormField).at(2), '2');
    await tester.pump();

    await tester.ensureVisible(find.byType(DropdownButtonFormField<int>));
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('3 cÃ´modos'));
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Ãrea estimada: 7,00 mÂ²'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ãrea estimada: 7,00 mÂ²'), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Continuar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();

    expect(find.byType(FloorPlanEditorPage), findsOneWidget);
    expect(find.textContaining('7,00 mÂ²'), findsOneWidget);
    expect(find.text('Adicionar cÃ´modo'), findsOneWidget);
    expect(find.byType(CustomPaint), findsWidgets);

    final Finder floorPlanCanvas = find.byWidgetPredicate(
      (widget) => widget is CustomPaint && widget.painter is FloorPlanPainter,
    );
    final FloorPlanPainter painter =
        tester.widget<CustomPaint>(floorPlanCanvas).painter!
            as FloorPlanPainter;
    expect(painter.plan.rooms, hasLength(3));
    expect(painter.plan.builtAreaM2, closeTo(7, 1e-9));
    expect(
      find.text('Selecione um cÃ´modo ou comece a desenhar outro.'),
      findsOneWidget,
    );
  });

  testWidgets('validates required fields and measure limits', (tester) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: CaptureMeasuresPage(input: input)),
    );

    await tester.scrollUntilVisible(
      find.text('Continuar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pump();

    expect(find.text('Informe um nÃºmero vÃ¡lido'), findsNWidgets(2));

    await tester.enterText(find.byType(TextFormField).at(0), 'Meio ambiente');
    await tester.enterText(find.byType(TextFormField).at(1), '101');
    await tester.enterText(find.byType(TextFormField).at(2), '-1');
    await tester.scrollUntilVisible(
      find.text('Continuar'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Continuar'));
    await tester.tap(find.text('Continuar'));
    await tester.pump();

    expect(find.text('MÃ¡ximo de 100 m'), findsOneWidget);
    expect(find.text('Deve ser maior que zero'), findsOneWidget);
  });

  testWidgets('ARCore unsupported devices can return to manual entry', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CaptureMeasuresPage(
          input: input,
          arMeasurementController: _UnsupportedArMeasurementController(),
        ),
      ),
    );

    await tester.tap(find.text('Preencher com escaneamento AR'));
    await tester.pumpAndSettle();

    expect(
      find.text('Este aparelho nÃ£o estÃ¡ disponÃ­vel para mediÃ§Ã£o ARCore.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Voltar ao preenchimento manual'));
    await tester.pumpAndSettle();

    expect(find.text('Medidas do ambiente'), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(4));
  });

  testWidgets('reliable AI estimate fills empty fields and shows confidence', (
    tester,
  ) async {
    final image = File('${Directory.systemTemp.path}/estimate-test.png')
      ..writeAsBytesSync([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    addTearDown(() => image.deleteSync());
    const photo = CapturedInput(
      path: '',
      name: 'room.png',
      mode: CaptureMode.camera,
    );
    final photoInput = CapturedInput(
      path: image.path,
      name: photo.name,
      mode: photo.mode,
    );
    final estimator = _FakeEstimator(
      const RoomEstimate(
        widthM: 3,
        lengthM: 5,
        heightM: 2.7,
        roomType: 'sala',
        confidence: EstimateConfidence.medium,
        references: ['porta ao fundo'],
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CaptureMeasuresPage(
          input: photoInput,
          autoEstimate: true,
          roomEstimator: estimator,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(estimator.calls, 1);
    expect(
      find.textContaining('Estimativa por IA (confianÃ§a mÃ©dia)'),
      findsOneWidget,
    );
    expect(find.text('porta ao fundo'), findsOneWidget);
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).at(0))
          .controller!
          .text,
      'Sala',
    );
    expect(
      tester
          .widget<TextFormField>(find.byType(TextFormField).at(1))
          .controller!
          .text,
      '3,00',
    );
    await tester.enterText(find.byType(TextFormField).at(1), '4');
    expect(find.textContaining('Estimativa por IA'), findsOneWidget);
  });

  testWidgets(
    'low confidence does not fill fields and consent false skips call',
    (tester) async {
      final image = File('${Directory.systemTemp.path}/estimate-test-low.png')
        ..writeAsBytesSync([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
      addTearDown(() => image.deleteSync());
      final estimator = _FakeEstimator(
        const RoomEstimate(
          notes: 'Faltou referÃªncia.',
          confidence: EstimateConfidence.low,
        ),
      );
      final input = CapturedInput(
        path: image.path,
        name: 'room.png',
        mode: CaptureMode.camera,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CaptureMeasuresPage(
            input: input,
            autoEstimate: true,
            roomEstimator: estimator,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(estimator.calls, 1);
      expect(
        find.textContaining('Fotografe do canto do cÃ´modo'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextFormField>(find.byType(TextFormField).at(1))
            .controller!
            .text,
        isEmpty,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: CaptureMeasuresPage(
            input: input,
            autoEstimate: false,
            roomEstimator: estimator,
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(estimator.calls, 1);
    },
  );

  testWidgets('quota failure leaves the manual form usable', (tester) async {
    final image = File('${Directory.systemTemp.path}/estimate-test-error.png')
      ..writeAsBytesSync([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    addTearDown(() => image.deleteSync());
    final estimator = _FakeEstimator(
      const RoomEstimate(),
      error: EstimateQuotaExceeded(),
    );
    final input = CapturedInput(
      path: image.path,
      name: 'room.png',
      mode: CaptureMode.camera,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: CaptureMeasuresPage(
          input: input,
          autoEstimate: true,
          roomEstimator: estimator,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('Você atingiu o limite diário'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Continuar'),
      180,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Continuar'))
          .onPressed,
      isNotNull,
    );
  });
}
