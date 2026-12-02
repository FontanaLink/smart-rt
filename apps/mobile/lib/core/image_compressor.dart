import 'dart:typed_data';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_image_compress/flutter_image_compress.dart';

/// Compresses uploaded bukti transfer / foto laporan to <= 1080px (~120-150 KB)
/// so Supabase Free Tier 1 GB Storage comfortably stores ~6,500+ photos.
class RtImageCompressor {
  static Future<Uint8List> compressForUpload(Uint8List rawBytes) async {
    if (kIsWeb || rawBytes.lengthInBytes <= 160 * 1024) {
      return rawBytes;
    }
    final compressed = await FlutterImageCompress.compressWithList(
      rawBytes,
      minWidth: 1080,
      minHeight: 1080,
      quality: 72,
      format: CompressFormat.jpeg,
    );
    return compressed.isNotEmpty ? compressed : rawBytes;
  }
}
