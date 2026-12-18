import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

enum PhotoSource { camera, gallery }

/// Picks a photo and returns its local path (null if cancelled). Compressed
/// on capture to at most 1600 px at JPEG quality 75 (FR-4.1, NFR-11).
/// Overridden in tests.
final photoPickerProvider = Provider<Future<String?> Function(PhotoSource)>(
  (ref) => (source) async {
    final photo = await ImagePicker().pickImage(
      source: source == PhotoSource.camera
          ? ImageSource.camera
          : ImageSource.gallery,
      maxWidth: 1600,
      maxHeight: 1600,
      imageQuality: 75,
    );
    return photo?.path;
  },
);
