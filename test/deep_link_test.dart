import 'package:easy_languages/domain/phrase.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('accepts a widget link without tying it to an existing phrase', () {
    expect(
      phraseIdFromWidgetUri(
        Uri.parse('easylanguages://phrase/at-my-desk?homeWidget=1'),
      ),
      'at-my-desk',
    );
    expect(
      phraseIdFromWidgetUri(
        Uri.parse('easylanguages://phrase/deleted-phrase?homeWidget=1'),
      ),
      'deleted-phrase',
    );
  });

  test('rejects unrelated or malformed links', () {
    for (final link in [
      'https://phrase/at-my-desk?homeWidget=1',
      'easylanguages://other/at-my-desk?homeWidget=1',
      'easylanguages://phrase/at-my-desk',
      'easylanguages://phrase/a/b?homeWidget=1',
      'easylanguages://phrase/%2F?homeWidget=1',
    ]) {
      expect(phraseIdFromWidgetUri(Uri.parse(link)), isNull, reason: link);
    }
    expect(phraseIdFromWidgetUri(null), isNull);
  });
}
