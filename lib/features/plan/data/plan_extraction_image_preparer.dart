import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:printing/printing.dart';

class PreparedPlanImage {
  final Uint8List bytes;
  final String mimeType;
  final int width;
  final int height;

  const PreparedPlanImage({
    required this.bytes,
    required this.mimeType,
    required this.width,
    required this.height,
  });
}

/// Prepara uma página de imagem ou PDF para extração e envia sempre PNG.
/// PDFs usam a primeira página como imagem de análise; o PDF original continua
/// sendo guardado como referência pelo fluxo normal do editor.
Future<PreparedPlanImage> preparePlanExtractionImage({
  required String path,
  required bool isPdf,
}) async {
  Uint8List source = await File(path).readAsBytes();
  if (isPdf) {
    bool foundFirstPage = false;
    await for (final page in Printing.raster(
      source,
      pages: const [0],
      dpi: 130,
    )) {
      source = await page.toPng();
      foundFirstPage = true;
      break;
    }
    if (!foundFirstPage) {
      throw const FormatException(
        'O PDF não possui uma primeira página renderizável.',
      );
    }
  }

  Future<PreparedPlanImage> encode(int targetWidth) async {
    final codec = await ui.instantiateImageCodec(
      source,
      targetWidth: targetWidth,
      allowUpscaling: false,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null)
          throw const FormatException('Não foi possível codificar a página.');
        return PreparedPlanImage(
          bytes: data.buffer.asUint8List(
            data.offsetInBytes,
            data.lengthInBytes,
          ),
          mimeType: 'image/png',
          width: frame.image.width,
          height: frame.image.height,
        );
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  var prepared = await encode(1280);
  if (prepared.bytes.length > 1536 * 1024) prepared = await encode(960);
  if (prepared.bytes.length > 3_000_000) {
    throw const FormatException('A página excede o limite para análise.');
  }
  return prepared;
}
