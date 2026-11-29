import 'dart:typed_data';
import 'dart:ui' as ui;

class PreparedRoomImage {
  final Uint8List bytes;
  final String mimeType;
  const PreparedRoomImage(this.bytes, this.mimeType);
}

String? detectRoomImageMimeType(List<int> bytes) {
  if (bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47)
    return 'image/png';
  if (bytes.length >= 3 &&
      bytes[0] == 0xff &&
      bytes[1] == 0xd8 &&
      bytes[2] == 0xff)
    return 'image/jpeg';
  if (bytes.length >= 12 &&
      String.fromCharCodes(bytes.sublist(0, 4)) == 'RIFF' &&
      String.fromCharCodes(bytes.sublist(8, 12)) == 'WEBP')
    return 'image/webp';
  return null;
}

Future<PreparedRoomImage> prepareRoomImage(Uint8List source) async {
  const targetSize = 1536 * 1024;
  final mime = detectRoomImageMimeType(source);
  if (mime != null && source.length <= targetSize)
    return PreparedRoomImage(source, mime);
  Future<Uint8List> encode(int width) async {
    final codec = await ui.instantiateImageCodec(
      source,
      targetWidth: width,
      allowUpscaling: false,
    );
    try {
      final frame = await codec.getNextFrame();
      try {
        final data = await frame.image.toByteData(
          format: ui.ImageByteFormat.png,
        );
        if (data == null) throw const FormatException('Imagem inválida.');
        return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } finally {
        frame.image.dispose();
      }
    } finally {
      codec.dispose();
    }
  }

  var bytes = await encode(1280);
  if (bytes.length > targetSize) bytes = await encode(960);
  if (bytes.length > 3_000_000)
    throw const FormatException('Imagem acima do limite permitido.');
  return PreparedRoomImage(bytes, 'image/png');
}
