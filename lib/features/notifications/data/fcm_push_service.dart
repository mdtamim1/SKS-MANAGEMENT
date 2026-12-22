import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart' show VoidCallback, kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

/// Optional Firebase Cloud Messaging registration helper.
/// Gracefully becomes a no-op if Firebase project config (`google-services.json`
/// or `--dart-define=FIREBASE_API_KEY=...`) has not been provisioned yet.
class FcmPushService {
  FcmPushService(this._client);

  final SupabaseClient _client;
  bool _initialized = false;
  bool _firebaseReady = false;
  String? _lastSyncedToken;

  static const _apiKey = String.fromEnvironment('FIREBASE_API_KEY');
  static const _appId = String.fromEnvironment('FIREBASE_APP_ID');
  static const _senderId = String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID');
  static const _projectId = String.fromEnvironment('FIREBASE_PROJECT_ID');

  Future<void> initializeAndSync({VoidCallback? onForegroundPush}) async {
    if (!_initialized) {
      _initialized = true;
      try {
        if (Firebase.apps.isEmpty) {
          if (_apiKey.isNotEmpty &&
              _appId.isNotEmpty &&
              _senderId.isNotEmpty &&
              _projectId.isNotEmpty) {
            await Firebase.initializeApp(
              options: const FirebaseOptions(
                apiKey: _apiKey,
                appId: _appId,
                messagingSenderId: _senderId,
                projectId: _projectId,
              ),
            );
            _firebaseReady = true;
          } else if (!kIsWeb) {
            await Firebase.initializeApp();
            _firebaseReady = true;
          }
        } else {
          _firebaseReady = true;
        }
      } catch (_) {
        _firebaseReady = false;
      }

      if (_firebaseReady) {
        try {
          await FirebaseMessaging.instance.requestPermission();
          FirebaseMessaging.instance.onRegistered.listen(_syncToken);
          FirebaseMessaging.onMessage.listen((_) => onForegroundPush?.call());
        } catch (_) {}
      }
    }

    if (!_firebaseReady) return;

    try {
      await FirebaseMessaging.instance.register();
    } catch (_) {}
  }

  Future<void> _syncToken(String token) async {
    if (token == _lastSyncedToken) return;
    if (_client.auth.currentSession == null) return;
    try {
      await _client.rpc(
        'update_fcm_token',
        params: {'p_fcm_token': token},
      );
      _lastSyncedToken = token;
    } catch (_) {}
  }
}
