import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

Future<bool> downloadCsvFile(String filename, String csvContent) {
  return downloadTextFile(filename, csvContent, 'text/csv;charset=utf-8');
}

Future<bool> downloadJsonFile(String filename, String jsonContent) {
  return downloadTextFile(filename, jsonContent, 'application/json;charset=utf-8');
}

Future<bool> downloadTextFile(
  String filename,
  String content,
  String mimeType,
) async {
  final bytes = Uint8List.fromList(utf8.encode(content));
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: mimeType),
  );
  final url = web.URL.createObjectURL(blob);
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..download = filename;
  anchor.click();
  web.URL.revokeObjectURL(url);
  return true;
}
