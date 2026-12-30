import 'dart:io';
import 'dart:typed_data';

Future<String?> downloadPdfBytes(Uint8List bytes, String filename) async {
  final targetDir = await _resolveDownloadsDirectory();
  final separator = Platform.pathSeparator;
  final sanitized = filename.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
  final file = File('${targetDir.path}$separator$sanitized');
  await file.writeAsBytes(bytes, flush: true);
  return file.path;
}

Future<Directory> _resolveDownloadsDirectory() async {
  final candidates = <String>[
    if (Platform.isWindows && Platform.environment['USERPROFILE'] != null)
      '${Platform.environment['USERPROFILE']}\\Downloads',
    if (!Platform.isWindows && Platform.environment['HOME'] != null)
      '${Platform.environment['HOME']}/Downloads',
    if (Platform.isAndroid) '/storage/emulated/0/Download',
  ];

  for (final path in candidates) {
    final dir = Directory(path);
    if (await dir.exists()) {
      return dir;
    }
  }

  return Directory.systemTemp;
}
