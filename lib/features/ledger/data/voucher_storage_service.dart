import 'dart:typed_data';

import 'package:image/image.dart' as img;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

class VoucherStorageService {
  VoucherStorageService(this._client);

  final SupabaseClient _client;

  static const int maxBytes = 5 * 1024 * 1024; // 5 MiB

  /// Re-encodes image to clean JPEG (strips EXIF metadata) and compresses to <= 5 MiB.
  Uint8List compressAndStripExif(Uint8List rawBytes) {
    final decoded = img.decodeImage(rawBytes);
    if (decoded == null) {
      throw const FormatException('Unsupported or corrupted image file.');
    }
    final resized = decoded.width > 1400
        ? img.copyResize(decoded, width: 1400)
        : decoded;
    final jpeg = Uint8List.fromList(img.encodeJpg(resized, quality: 82));
    if (jpeg.lengthInBytes > maxBytes) {
      throw const FormatException('Compressed voucher exceeds 5 MiB limit.');
    }
    return jpeg;
  }

  Future<String> uploadVoucherPhoto({
    required Uint8List rawBytes,
    required String treatment,
  }) async {
    final folder = treatment == 'shared_investment'
        ? 'shared_investment'
        : 'operating';
    final cleanBytes = compressAndStripExif(rawBytes);
    final path = '$folder/${const Uuid().v4()}.jpg';
    await _client.storage.from('vouchers').uploadBinary(
          path,
          cleanBytes,
          fileOptions: const FileOptions(
            contentType: 'image/jpeg',
            upsert: false,
          ),
        );
    return path;
  }

  /// Generates a 5-minute signed URL for private receipt viewing.
  Future<String> getSignedVoucherUrl(String path) {
    return _client.storage.from('vouchers').createSignedUrl(path, 300);
  }
}
