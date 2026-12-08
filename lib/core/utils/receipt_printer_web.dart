import 'dart:js_interop';

@JS('window.print')
external void _windowPrint();

Future<bool> printReceiptText(String title, String receiptText) async {
  _windowPrint();
  return true;
}
