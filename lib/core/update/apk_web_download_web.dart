import 'package:web/web.dart' as web;

void triggerBrowserUrlDownload(String url, {String? downloadFilename}) {
  final anchor = web.document.createElement('a') as web.HTMLAnchorElement
    ..href = url
    ..target = '_blank'
    ..rel = 'noopener';
  if (downloadFilename != null && downloadFilename.isNotEmpty) {
    anchor.download = downloadFilename;
  }
  web.document.body?.append(anchor);
  anchor.click();
  anchor.remove();
}
