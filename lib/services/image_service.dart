import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

enum PhotoSource { camera, gallery }

sealed class PickResult {
  const PickResult();
}

class PickedPhoto extends PickResult {
  const PickedPhoto(this.path);
  final String path;
}

class PickCancelled extends PickResult {
  const PickCancelled();
}

/// Camera or photo permission was refused. The UI explains it and offers the
/// other source and the system settings.
class PickDenied extends PickResult {
  const PickDenied(this.source);
  final PhotoSource source;
}

class PickFailed extends PickResult {
  const PickFailed();
}

abstract interface class ImageSourceService {
  Future<PickResult> pick(PhotoSource source);
}

class SystemImageSourceService implements ImageSourceService {
  SystemImageSourceService([ImagePicker? picker])
    : _picker = picker ?? ImagePicker();
  final ImagePicker _picker;

  // The long edge is limited here, before analysis, so full-resolution copies
  // are not kept around. The plugin also applies EXIF orientation when it
  // resizes, so boxes and display use the same upright image.
  static const maxEdge = 1600.0;

  @override
  Future<PickResult> pick(PhotoSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source == PhotoSource.camera
            ? ImageSource.camera
            : ImageSource.gallery,
        maxWidth: maxEdge,
        maxHeight: maxEdge,
        imageQuality: 88,
        requestFullMetadata: false,
      );
      if (file == null) return const PickCancelled();
      if (await File(file.path).length() == 0) return const PickFailed();
      return PickedPhoto(file.path);
    } catch (error) {
      final text = error.toString();
      if (text.contains('access_denied') || text.contains('permission')) {
        return PickDenied(source);
      }
      return const PickFailed();
    }
  }
}

/// Keeps lesson photos in app storage. The picker may hand back a cache file
/// that the system can delete, so a lesson is only "saved" after this copy.
abstract interface class ImageStore {
  Future<String> persist(String sourcePath, String name);
  Future<void> delete(String storedPath);
}

class AppImageStore implements ImageStore {
  Future<Directory> _directory() async {
    final base = await getApplicationSupportDirectory();
    final directory = Directory(path.join(base.path, 'lesson_images'));
    await directory.create(recursive: true);
    return directory;
  }

  @override
  Future<String> persist(String sourcePath, String name) async {
    final directory = await _directory();
    final extension = path.extension(sourcePath).toLowerCase();
    final target = path.join(
      directory.path,
      '$name${extension.isEmpty ? '.jpg' : extension}',
    );
    if (path.equals(sourcePath, target)) return target;
    await File(sourcePath).copy(target);
    return target;
  }

  @override
  Future<void> delete(String storedPath) async {
    final file = File(storedPath);
    if (await file.exists()) await file.delete();
  }
}
