import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';

/// Stores a random installation UUID in secure storage (never a hardware ID).
class DeviceFingerprintService {
  DeviceFingerprintService({FlutterSecureStorage? storage})
      : _storage = storage ?? const FlutterSecureStorage();

  static const _storageKey = 'sks_installation_fingerprint_v1';
  static const _selectedPortalKey = 'sks_selected_portal_v1';
  static const _guestModeKey = 'sks_guest_mode_v1';

  final FlutterSecureStorage _storage;
  String? _inMemoryFallback;
  bool _guestFallback = false;

  Future<String> getOrCreateFingerprint() async {
    if (_inMemoryFallback != null) return _inMemoryFallback!;
    try {
      final existing = await _storage.read(key: _storageKey);
      if (existing != null && existing.isNotEmpty) {
        _inMemoryFallback = existing;
        return existing;
      }
      final created = const Uuid().v4();
      await _storage.write(key: _storageKey, value: created);
      _inMemoryFallback = created;
      return created;
    } catch (_) {
      _inMemoryFallback ??= const Uuid().v4();
      return _inMemoryFallback!;
    }
  }

  Future<void> savePendingPortal(String portalDbValue) async {
    try {
      await _storage.write(key: _selectedPortalKey, value: portalDbValue);
    } catch (_) {}
  }

  Future<String?> readPendingPortal() async {
    try {
      return await _storage.read(key: _selectedPortalKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> clearPendingPortal() async {
    try {
      await _storage.delete(key: _selectedPortalKey);
    } catch (_) {}
  }

  Future<void> saveGuestMode(bool enabled) async {
    _guestFallback = enabled;
    try {
      if (enabled) {
        await _storage.write(key: _guestModeKey, value: 'true');
      } else {
        await _storage.delete(key: _guestModeKey);
      }
    } catch (_) {}
  }

  Future<bool> readGuestMode() async {
    try {
      final raw = await _storage.read(key: _guestModeKey);
      if (raw != null) return raw == 'true';
    } catch (_) {}
    return _guestFallback;
  }

  Future<void> clearGuestMode() async => saveGuestMode(false);

  String deviceLabel() {
    if (kIsWeb) return 'Web Desktop Browser';
    return 'Android Mobile App';
  }
}
