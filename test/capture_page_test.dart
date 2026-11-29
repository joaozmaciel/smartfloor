import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smartfloor/features/capture/domain/entities/capture_mode.dart';
import 'package:smartfloor/features/capture/domain/entities/captured_input.dart';
import 'package:smartfloor/features/capture/domain/entities/ar_room_measurements.dart';
import 'package:smartfloor/features/capture/data/ar_measurement_controller.dart';
import 'package:smartfloor/features/capture/domain/repositories/capture_repository.dart';
import 'package:smartfloor/features/capture/presentation/pages/capture_page.dart';
import 'package:smartfloor/features/capture/presentation/pages/capture_measures_page.dart';

class _FakeArController implements ArMeasurementController {
  _FakeArController(this.availability);
  final String availability;
  @override
  Stream<ArMeasurementEvent> get events => const Stream.empty();
  @override
  Future<String> checkAvailability() async => availability;
  @override
  Future<bool> requestCameraPermission() async => true;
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

class _FakeArPage extends StatelessWidget {
  const _FakeArPage();
  @override
  Widget build(BuildContext context) => Scaffold(
    body: TextButton(
      onPressed: () => Navigator.of(context)
          .pop(const ArRoomMeasurements(widthM: 3, lengthM: 5, heightM: 2.7)),
      child: const Text('Concluir scanner falso'),
    ),
  );
}

class FakeCaptureRepository implements CaptureRepository {
  final CapturedInput? input;
  CaptureMode? requestedMode;

  FakeCaptureRepository(this.input);

  @override
  Future<CapturedInput?> pickFromCamera() async {
    requestedMode = CaptureMode.camera;
    return input;
  }

  @override
  Future<CapturedInput?> pickImageOrPdf() async {
    requestedMode = CaptureMode.imageOrPdf;
    return input;
  }
}

void main() {
  testWidgets('importing a PDF opens its preview', (tester) async {
    const input = CapturedInput(
      path: 'C:/planta.pdf',
      name: 'planta.pdf',
      mode: CaptureMode.imageOrPdf,
    );
    final repository = FakeCaptureRepository(input);

    await tester.pumpWidget(
      MaterialApp(home: CapturePage(repository: repository)),
    );
    await tester.tap(find.text('Imagem ou PDF'));
    await tester.pumpAndSettle();

    expect(repository.requestedMode, CaptureMode.imageOrPdf);
    expect(find.text('Confira o arquivo'), findsOneWidget);
    expect(find.text('planta.pdf'), findsOneWidget);
    expect(find.text('Planta em PDF'), findsOneWidget);

    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    expect(find.byType(CaptureMeasuresPage), findsOneWidget);
  });

  testWidgets('canceling a capture stays on the selection page', (
    tester,
  ) async {
    final repository = FakeCaptureRepository(null);

    await tester.pumpWidget(
      MaterialApp(home: CapturePage(repository: repository)),
    );
    await tester.tap(find.text('Câmera'));
    await tester.pumpAndSettle();

    expect(repository.requestedMode, CaptureMode.camera);
    expect(find.text('Confira o arquivo'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('unsupported AR offers manual measurements', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: CapturePage(
          arMeasurementController: _FakeArController('unsupported'),
        ),
      ),
    );
    await tester.tap(find.text('AR / LiDAR'));
    await tester.pumpAndSettle();
    expect(find.text('Medição AR indisponível'), findsOneWidget);
    await tester.tap(find.text('Informar medidas manualmente'));
    await tester.pumpAndSettle();
    expect(find.byType(CaptureMeasuresPage), findsOneWidget);
  });

  testWidgets(
    'available AR opens the scanner route and carries its measurements',
    (tester) async {
      final controller = _FakeArController('supported');
      await tester.pumpWidget(
        MaterialApp(
          home: CapturePage(
            arMeasurementController: controller,
            arPageBuilder: (_) => const _FakeArPage(),
          ),
        ),
      );
      await tester.tap(find.text('AR / LiDAR'));
      await tester.pumpAndSettle();
      expect(find.byType(_FakeArPage), findsOneWidget);
      await tester.tap(find.text('Concluir scanner falso'));
      await tester.pumpAndSettle();
      expect(find.byType(CaptureMeasuresPage), findsOneWidget);
      final page = tester.widget<CaptureMeasuresPage>(
        find.byType(CaptureMeasuresPage),
      );
      expect(page.initialMeasurements?.widthM, 3);
      expect(page.initialDimensionsSource, 'ar');
    },
  );
}
