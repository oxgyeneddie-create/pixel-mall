// lib/utils/mime_type_helper.dart
//
// Shared image content-type mapper. product_service.dart and
// store_service.dart both upload images with FileOptions(upsert: true)
// but neither sets a contentType, so Supabase Storage falls back to a
// generic type — this fixes that in one place instead of duplicating
// the mapping in each service.
//
// Falls back to application/octet-stream for unrecognized extensions
// rather than guessing a specific type; the file still uploads and
// serves fine, just without an ideal Content-Type header.

String mimeTypeForPath(String path) {
  final ext = path.split('.').last.toLowerCase();
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'webp':
      return 'image/webp';
    case 'heic':
      return 'image/heic';
    case 'heif':
      return 'image/heif';
    case 'gif':
      return 'image/gif';
    default:
      return 'application/octet-stream';
  }
}
