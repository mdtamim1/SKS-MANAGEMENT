import 'package:web/web.dart' as web;

bool isPhoneWebBrowser(double viewportWidth) {
  final ua = web.window.navigator.userAgent.toLowerCase();
  final looksMobileUa = ua.contains('iphone') ||
      ua.contains('ipod') ||
      (ua.contains('android') && ua.contains('mobile'));
  return looksMobileUa || viewportWidth < 600;
}
