import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:pasteboard/pasteboard.dart';

/// What the chart page's snapshot menu asked for.
enum SnapshotAction { copy, download }

/// A PNG of the chart from the page's snapshot menu, copied to the
/// clipboard or saved where the user picks.
abstract final class ChartSnapshot {
  /// The file name offered when saving: `NIKL-2026-12-22-1059.png`.
  static String fileName(String symbol, DateTime at) {
    String two(int n) => n.toString().padLeft(2, '0');
    final name = symbol.trim().isEmpty
        ? 'chart'
        : symbol.trim().toUpperCase().replaceAll(RegExp(r'[^A-Z0-9._-]'), '_');
    return '$name-${at.year}-${two(at.month)}-${two(at.day)}-'
        '${two(at.hour)}${two(at.minute)}.png';
  }

  /// The PNG bytes in a page message ({png: base64}), or null when it
  /// isn't a PNG.
  static Uint8List? decode(Object? base64) {
    if (base64 is! String || base64.isEmpty) return null;
    final Uint8List bytes;
    try {
      bytes = base64Decode(base64);
    } on FormatException {
      return null;
    }
    const magic = [0x89, 0x50, 0x4E, 0x47];
    if (bytes.length < 8) return null;
    for (var i = 0; i < magic.length; i++) {
      if (bytes[i] != magic[i]) return null;
    }
    return bytes;
  }

  /// Copies [png] to the clipboard as an image.
  static Future<void> copy(Uint8List png) => Pasteboard.writeImage(png);

  /// Asks where to save [png]; true once saved, false if the user
  /// cancelled.
  static Future<bool> download(Uint8List png, String fileName) async {
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Save chart image',
      fileName: fileName,
      bytes: png,
      mimeType: 'image/png',
    );
    return saved != null;
  }
}
