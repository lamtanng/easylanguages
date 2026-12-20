import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Remembers that the welcome pages were seen, so they show once per install.
abstract interface class OnboardingStore {
  Future<bool> seen();
  Future<void> markSeen();
}

/// A marker file in the app's own folder: it goes away with the app, so a
/// fresh install shows the welcome again.
class FileOnboardingStore implements OnboardingStore {
  Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/onboarding_done');
  }

  @override
  Future<bool> seen() async => (await _file()).exists();

  @override
  Future<void> markSeen() async {
    final file = await _file();
    await file.create(recursive: true);
  }
}
