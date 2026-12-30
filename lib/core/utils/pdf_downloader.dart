import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'pdf_downloader_stub.dart'
    if (dart.library.js_interop) 'pdf_downloader_web.dart'
    if (dart.library.io) 'pdf_downloader_io.dart' as impl;

/// Function signature for saving or downloading generated PDF bytes.
typedef PdfDownloadHandler = Future<String?> Function(
  Uint8List bytes,
  String filename,
);

/// Downloads (on Web) or saves (on Desktop/Mobile) [bytes] as [filename].
///
/// Returns the downloaded filename (on Web) or saved file path (on IO), or
/// `null` if downloading is unsupported on the current target.
Future<String?> downloadPdfBytes(Uint8List bytes, String filename) {
  return impl.downloadPdfBytes(bytes, filename);
}

/// Riverpod provider wrapping [downloadPdfBytes] so tests can intercept downloads.
final pdfDownloadHandlerProvider = Provider<PdfDownloadHandler>((ref) {
  return downloadPdfBytes;
});
