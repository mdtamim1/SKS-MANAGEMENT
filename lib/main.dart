import 'main_mobile.dart' as mobile;

/// Default entrypoint points strictly to the mobile surface so bare builds
/// never accidentally bundle web-only admin code into the Android APK.
/// Web builds explicitly target `lib/main_web.dart`.
Future<void> main() => mobile.main();
