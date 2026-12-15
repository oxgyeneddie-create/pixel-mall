// lib/utils/photo_crop.dart
//
// Pick a photo, then show a crop screen with a live preview before anything
// is uploaded. Every photo upload in the app goes through here, so the crop
// always looks and behaves the same.
//
//   PhotoKind.cover  16:9, locked   a cover or vehicle photo; the frame is
//                                   the shape the cards and pages show
//   PhotoKind.logo   1:1, locked    a profile photo or logo; the circle or
//                                   square on cards is never cut wrongly
//   PhotoKind.free   free shape     product, dish, room and service photos
//
// pickCropped() returns an XFile, so call sites keep using x.path as before.
// Backing out of the crop screen cancels the pick (null). If the native crop
// screen cannot open (missing setup), the original photo is used and the
// problem is logged, so an upload is never blocked by cropping.
//
// Setup: image_cropper in pubspec.yaml, and UCropActivity in
// android/app/src/main/AndroidManifest.xml.

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:image_cropper/image_cropper.dart';
import 'package:image_picker/image_picker.dart';

enum PhotoKind {
  cover(
    ratioX: 16,
    ratioY: 9,
    maxWidth: 1400,
    quality: 85,
    locked: true,
    title: 'Crop cover photo',
  ),
  logo(
    ratioX: 1,
    ratioY: 1,
    maxWidth: 500,
    quality: 90,
    locked: true,
    title: 'Crop profile photo',
  ),
  free(
    ratioX: 4,
    ratioY: 3,
    maxWidth: 1400,
    quality: 85,
    locked: false,
    title: 'Crop photo',
  );

  const PhotoKind({
    required this.ratioX,
    required this.ratioY,
    required this.maxWidth,
    required this.quality,
    required this.locked,
    required this.title,
  });

  final double ratioX;
  final double ratioY;
  final int maxWidth;
  final int quality;
  final bool locked;
  final String title;
}

/// Walnut, the brand colour (see PMColors.primary).
const Color _walnut = Color(0xFF6B4226);

final ImagePicker _picker = ImagePicker();

/// Picks one photo from the gallery and crops it. Null when the person
/// cancels the pick or the crop.
Future<XFile?> pickCropped(PhotoKind kind) async {
  final picked = await _picker.pickImage(
    source: ImageSource.gallery,
    maxWidth: kind.maxWidth.toDouble(),
    imageQuality: kind.quality,
  );
  if (picked == null) return null;
  return cropPhoto(picked, kind);
}

/// Crops a photo that is already picked. Null when the person cancels.
/// With [keepOnCancel] the original comes back instead, for lists of photos
/// where skipping the crop for one of them is fine.
Future<XFile?> cropPhoto(
  XFile file,
  PhotoKind kind, {
  bool keepOnCancel = false,
}) async {
  try {
    final cropped = await ImageCropper().cropImage(
      sourcePath: file.path,
      aspectRatio: kind.locked
          ? CropAspectRatio(ratioX: kind.ratioX, ratioY: kind.ratioY)
          : null,
      maxWidth: kind.maxWidth,
      compressFormat: ImageCompressFormat.jpg,
      compressQuality: kind.quality,
      uiSettings: [
        AndroidUiSettings(
          toolbarTitle: kind.title,
          toolbarColor: _walnut,
          toolbarWidgetColor: Colors.white,
          activeControlsWidgetColor: _walnut,
          lockAspectRatio: kind.locked,
          initAspectRatio: CropAspectRatioPreset.original,
        ),
        IOSUiSettings(
          title: kind.title,
          aspectRatioLockEnabled: kind.locked,
          resetAspectRatioEnabled: !kind.locked,
        ),
      ],
    );
    if (cropped == null) return keepOnCancel ? file : null;
    return XFile(cropped.path);
  } catch (e, st) {
    debugPrint('photo_crop: crop screen failed, using the original: $e\n$st');
    return file;
  }
}

/// Crops each photo of a multi-pick in turn (free shape). Cancelling one
/// keeps that photo as picked.
Future<List<XFile>> cropEach(List<XFile> files, {PhotoKind? kind}) async {
  final out = <XFile>[];
  for (final f in files) {
    final c = await cropPhoto(f, kind ?? PhotoKind.free, keepOnCancel: true);
    if (c != null) out.add(c);
  }
  return out;
}
