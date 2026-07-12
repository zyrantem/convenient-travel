import 'package:flutter_test/flutter_test.dart';
import 'package:glide_mobile/core/app_localizations.dart';

void main() {
  test('defaults to Polish only for Polish device locales', () {
    expect(defaultLanguageCode('pl'), 'pl');
    expect(defaultLanguageCode('pl-PL'), 'pl');
    expect(defaultLanguageCode('pl_PL'), 'pl');
    expect(defaultLanguageCode('en-PL'), 'en');
    expect(defaultLanguageCode('de-DE'), 'en');
  });

  group('Polish copy', () {
    const l = AppLocalizations('pl');

    test('keeps the product name while translating surrounding copy', () {
      expect(l.text('Your Glide'), 'Twój Glide');
      expect(l.text('Glide'), 'Glide');
    });

    test('uses natural Polish plural forms', () {
      expect(l.minutes(1), '1 minuta');
      expect(l.minutes(2), '2 minuty');
      expect(l.minutes(5), '5 minut');
      expect(l.minutes(12), '12 minut');
      expect(l.minutes(22), '22 minuty');
      expect(l.longerByMinutes(1), 'o 1 minutę dłużej');
    });

    test('localizes stable saved-place labels', () {
      expect(l.placeLabel('Home'), 'Dom');
      expect(l.placeLabel('Work'), 'Praca');
      expect(l.placeLabel('Rynek'), 'Rynek');
    });
  });
}
