import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart' show getCrc32;
import 'package:edna/camera/screenshot_format.dart';
import 'package:edna/camera/screenshot_journal.dart';
import 'package:path/path.dart' as path;
import 'package:xml/xml.dart';

const _rdf = 'http://www.w3.org/1999/02/22-rdf-syntax-ns#';
const _xmp = 'http://ns.adobe.com/xap/1.0/';
const _media = 'http://ns.adobe.com/xap/1.0/mm/';
const _edna = 'https://github.com/headcr4sh/edna/ns/screenshot/1.0/';
const _jpegTag = '$_xmp\x00';
const _pngTag = 'XML:com.adobe.xmp\x00\x00\x00\x00\x00';
const _maxPacket = 65535 - 2 - _jpegTag.length;

/// Only capture information stored in the photo travels with it to another
/// device. System addresses stay decimal strings through XML and JSON.
typedef ScreenshotMetadata = ({
  String? originalFile,
  DateTime? at,
  String? system,
  String? body,
  String? commander,
  String? systemAddress,
  bool? highRes,
});

Uint8List _packet(JournalScreenshot shot) {
  final xml = XmlBuilder();
  // Adobe's fixed XMP packet signature lets readers recognise the payload.
  xml.processing('xpacket', 'begin="\uFEFF" id="W5M0MpCehiHzreSzNTczkc9d"');
  xml.element(
    'x:xmpmeta',
    attributes: {'xmlns:x': 'adobe:ns:meta/'},
    nest: () {
      xml.element(
        'rdf:RDF',
        attributes: {'xmlns:rdf': _rdf},
        nest: () {
          xml.element(
            'rdf:Description',
            attributes: {
              'rdf:about': '',
              'xmlns:xmp': _xmp,
              'xmlns:xmpMM': _media,
              'xmlns:edna': _edna,
              'xmp:CreatorTool': 'E.D.N.A.',
              'xmp:CreateDate': shot.at.toUtc().toIso8601String(),
              'xmpMM:PreservedFileName': shot.file,
              'edna:System': ?shot.system,
              'edna:Body': ?shot.body,
              'edna:Commander': ?shot.commander,
              'edna:SystemAddress': ?shot.systemAddress,
              'edna:HighRes': isHighResScreenshotFilename(shot.file)
                  ? 'True'
                  : 'False',
            },
          );
        },
      );
    },
  );
  xml.processing('xpacket', 'end="w"');
  final packet = utf8.encode(xml.buildDocument().toXmlString());
  if (packet.length > _maxPacket) {
    throw const FormatException('Screenshot metadata too large');
  }
  return packet;
}

ScreenshotMetadata _parse(Uint8List packet) {
  final document = XmlDocument.parse(utf8.decode(packet));
  final entries = document.findAllElements('Description', namespaceUri: _rdf);
  String? field(String namespace, String name) {
    for (final entry in entries) {
      final value =
          entry.getAttribute(name, namespaceUri: namespace) ??
          entry.getElement(name, namespaceUri: namespace)?.innerText;
      if (value != null && value.trim().isNotEmpty) return value;
    }
    return null;
  }

  final date = field(_xmp, 'CreateDate');
  final file = field(_media, 'PreservedFileName');
  return (
    originalFile: file == null ? null : path.windows.basename(file),
    at: date == null ? null : DateTime.tryParse(date)?.toUtc(),
    system: field(_edna, 'System'),
    body: field(_edna, 'Body'),
    commander: field(_edna, 'Commander'),
    systemAddress: field(_edna, 'SystemAddress'),
    highRes: bool.tryParse(field(_edna, 'HighRes') ?? '', caseSensitive: false),
  );
}

Uint8List _uint32(int value, [Endian endian = Endian.big]) =>
    (ByteData(4)..setUint32(0, value, endian)).buffer.asUint8List();

/// Embed XMP without re-encoding or copying the potentially very large
/// compressed pixel buffer. The encoder has already produced a complete file.
void writeScreenshot(
  File file,
  Uint8List encoded,
  ScreenshotFormat format,
  JournalScreenshot shot,
  int width,
  int height,
) {
  final packet = _packet(shot);
  final data = ByteData.sublistView(encoded);
  final output = file.openSync(mode: FileMode.writeOnly);
  try {
    switch (format) {
      case ScreenshotFormat.png:
        // An uncompressed iTXt chunk immediately after IHDR.
        const afterHeader = 33;
        final chunk = Uint8List.fromList([
          ...('iTXt$_pngTag').codeUnits,
          ...packet,
        ]);
        output
          ..writeFromSync(encoded, 0, afterHeader)
          ..writeFromSync(_uint32(chunk.length - 4))
          ..writeFromSync(chunk)
          ..writeFromSync(_uint32(getCrc32(chunk)))
          ..writeFromSync(encoded, afterHeader);
      case ScreenshotFormat.jpeg:
        // Leave the JFIF APP0 marker first, then insert an XMP APP1 segment.
        final offset = data.getUint16(2) == 0xffe0 ? 4 + data.getUint16(4) : 2;
        final size = 2 + _jpegTag.length + packet.length;
        output
          ..writeFromSync(encoded, 0, offset)
          ..writeFromSync([0xff, 0xe1, size >> 8, size & 0xff])
          ..writeFromSync(_jpegTag.codeUnits)
          ..writeFromSync(packet)
          ..writeFromSync(encoded, offset);
      case ScreenshotFormat.webp:
        // Metadata requires extended WebP. Preserve existing feature flags
        // and introduce a VP8X header for the encoder's simple VP8/VP8L files.
        final firstChunk = String.fromCharCodes(encoded, 12, 16);
        final extended = firstChunk == 'VP8X';
        final padding = packet.length.isOdd ? 1 : 0;
        final riffSize =
            encoded.length + (extended ? 0 : 18) + packet.length + padding;
        output
          ..writeFromSync(encoded, 0, 4)
          ..writeFromSync(_uint32(riffSize, Endian.little));
        if (extended) {
          output
            ..writeFromSync(encoded, 8, 20)
            ..writeByteSync(encoded[20] | 0x04)
            ..writeFromSync(encoded, 21);
        } else {
          // VP8L stores its alpha flag in bit 28 of the packed dimensions.
          final alpha = firstChunk == 'VP8L' ? encoded[24] & 0x10 : 0;
          output
            ..writeFromSync(encoded, 8, 12)
            ..writeFromSync('VP8X'.codeUnits)
            ..writeFromSync(_uint32(10, Endian.little))
            ..writeFromSync([0x04 | alpha, 0, 0, 0])
            ..writeFromSync(_uint32(width - 1, Endian.little), 0, 3)
            ..writeFromSync(_uint32(height - 1, Endian.little), 0, 3)
            ..writeFromSync(encoded, 12);
        }
        output
          ..writeFromSync('XMP '.codeUnits)
          ..writeFromSync(_uint32(packet.length, Endian.little))
          ..writeFromSync(packet);
        if (padding != 0) output.writeByteSync(0);
    }
    output.flushSync();
    if (output.lengthSync() != output.positionSync() ||
        output.lengthSync() <= encoded.length) {
      throw const FileSystemException('Incomplete screenshot output');
    }
  } finally {
    output.closeSync();
  }
}

/// Follow container lengths, seeking past image data even when the XMP chunk
/// is at the end of a WebP file. Bound both the work and the XML size.
Future<ScreenshotMetadata?> readScreenshotMetadata(File file) async {
  if (path.extension(file.path).toLowerCase() == '.bmp') return null;
  RandomAccessFile? handle;
  try {
    final input = handle = await file.open();
    final header = await input.read(12);
    if (header.length < 12) return null;
    final jpeg = header[0] == 0xff && header[1] == 0xd8;
    final webp =
        String.fromCharCodes(header, 0, 4) == 'RIFF' &&
        String.fromCharCodes(header, 8, 12) == 'WEBP';
    if (!jpeg &&
        !webp &&
        ByteData.sublistView(header).getUint32(0) != 0x89504e47) {
      return null;
    }
    var offset = jpeg
        ? 2
        : webp
        ? 12
        : 8;
    for (var i = 0; i < 128; i++) {
      await input.setPosition(offset);
      final size = jpeg ? 4 : 8;
      final chunk = await input.read(size);
      if (chunk.length != size) break;
      final view = ByteData.sublistView(chunk);
      String? tag;
      int length;
      if (jpeg) {
        if (chunk[0] != 0xff || chunk[1] == 0xda || chunk[1] == 0xd9) break;
        if (chunk[1] == 0xe1) tag = _jpegTag;
        length = view.getUint16(2) - 2;
        if (length < 0) break;
        offset += size + length;
      } else if (webp) {
        if (String.fromCharCodes(chunk, 0, 4) == 'XMP ') tag = '';
        length = view.getUint32(4, Endian.little);
        offset += size + length + (length & 1);
      } else {
        final type = String.fromCharCodes(chunk, 4);
        if (type == 'IEND') break;
        if (type == 'iTXt') tag = _pngTag;
        length = view.getUint32(0);
        offset += size + length + 4; // CRC
      }
      if (tag == null ||
          length <= tag.length ||
          length - tag.length > _maxPacket) {
        continue;
      }
      final bytes = await input.read(length);
      if (bytes.length == length &&
          String.fromCharCodes(bytes, 0, tag.length) == tag) {
        return _parse(Uint8List.sublistView(bytes, tag.length));
      }
    }
  } on Exception {
    // Missing, incomplete or malformed XMP should not hide the picture.
  } finally {
    await handle?.close();
  }
  return null;
}
