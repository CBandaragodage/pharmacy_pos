import 'dart:js_interop';
import 'dart:typed_data';

@JS('Blob')
extension type _JSBlob._(JSObject _) implements JSObject {
  external factory _JSBlob(
    JSArray<JSUint8Array> parts,
    _JSBlobPropertyBag options,
  );
}

extension type _JSBlobPropertyBag._(JSObject _) implements JSObject {
  external factory _JSBlobPropertyBag({String type});
}

@JS('URL')
extension type _JSUrl._(JSObject _) implements JSObject {
  external static String createObjectURL(_JSBlob blob);
  external static void revokeObjectURL(String url);
}

@JS('document')
external _JSDocument get _document;

extension type _JSDocument._(JSObject _) implements JSObject {
  external _JSAnchorElement createElement(String tagName);
  external _JSBody? get body;
}

extension type _JSBody._(JSObject _) implements JSObject {
  external void appendChild(_JSAnchorElement child);
  external void removeChild(_JSAnchorElement child);
}

extension type _JSAnchorElement._(JSObject _) implements JSObject {
  external set href(String value);
  external set download(String value);
  external set style(String value);
  external void click();
}

Future<String?> downloadPdfBytes(Uint8List bytes, String filename) async {
  final blob = _JSBlob(
    <JSUint8Array>[bytes.toJS].toJS,
    _JSBlobPropertyBag(type: 'application/pdf'),
  );
  final url = _JSUrl.createObjectURL(blob);
  final anchor = _document.createElement('a')
    ..href = url
    ..download = filename
    ..style = 'display: none;';

  final body = _document.body;
  body?.appendChild(anchor);
  anchor.click();
  body?.removeChild(anchor);
  _JSUrl.revokeObjectURL(url);
  return filename;
}
