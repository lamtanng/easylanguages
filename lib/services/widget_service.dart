import 'dart:convert';
import 'dart:io';

import 'package:home_widget/home_widget.dart';

import '../domain/phrase.dart';

abstract interface class WidgetService {
  bool get supported;
  Future<void> publish(StudyData data);
  Future<Uri?> initialLink();
  Stream<Uri?> get links;
}

class IosWidgetService implements WidgetService {
  static const groupId = String.fromEnvironment(
    'APP_GROUP_ID',
    defaultValue: 'group.com.example.easylanguages',
  );

  @override
  bool get supported => Platform.isIOS;

  @override
  Future<void> publish(StudyData data) async {
    if (!supported) return;
    await HomeWidget.setAppGroupId(groupId);
    // One JSON value avoids a widget reading half of an updated snapshot.
    final saved = await HomeWidget.saveWidgetData<String>(
      'phrase_snapshot',
      jsonEncode(data.toWidgetJson()),
    );
    if (saved != true) throw StateError('Widget snapshot was not saved.');
    final updated = await HomeWidget.updateWidget(iOSName: 'PhraseWidget');
    if (updated != true) throw StateError('Widget refresh was not requested.');
  }

  @override
  Future<Uri?> initialLink() async =>
      supported ? HomeWidget.initiallyLaunchedFromHomeWidget() : null;

  @override
  Stream<Uri?> get links =>
      supported ? HomeWidget.widgetClicked : const Stream.empty();
}
