class AppLocalizations {
  final String languageCode;

  const AppLocalizations(this.languageCode);

  bool get isPolish => languageCode == 'pl';

  String text(String english) =>
      isPolish ? (_polish[english] ?? english) : english;

  String replace(String english, Map<String, Object> values) {
    var result = text(english);
    for (final entry in values.entries) {
      result = result.replaceAll('{${entry.key}}', '${entry.value}');
    }
    return result;
  }

  String placeLabel(String label) {
    if (label == 'Home') return text('Home');
    if (label == 'Work') return text('Work');
    return label;
  }

  String minutes(int count) {
    if (!isPolish) return '$count ${count == 1 ? 'minute' : 'minutes'}';
    return '$count ${_polishNoun(count, 'minuta', 'minuty', 'minut')}';
  }

  String aboutMinutes(int count) {
    if (!isPolish) return minutes(count);
    return '$count ${count == 1 ? 'minuty' : 'minut'}';
  }

  String longerByMinutes(int count) {
    if (!isPolish) return '${minutes(count)} longer';
    if (count == 1) return 'o 1 minutę dłużej';
    return 'o $count ${_polishNoun(count, 'minutę', 'minuty', 'minut')} dłużej';
  }

  String turns(int count) => isPolish
      ? '$count ${_polishNoun(count, 'skręt', 'skręty', 'skrętów')}'
      : '$count ${count == 1 ? 'turn' : 'turns'}';

  String slowPatches(int count) => isPolish
      ? '$count ${_polishNoun(count, 'wolniejszy odcinek', 'wolniejsze odcinki', 'wolniejszych odcinków')}'
      : '$count ${count == 1 ? 'slow patch' : 'slow patches'}';

  String commutes(int count) => isPolish
      ? '$count ${_polishNoun(count, 'płynny przejazd', 'płynne przejazdy', 'płynnych przejazdów')}'
      : '$count smooth ${count == 1 ? 'commute' : 'commutes'}';

  String signalCount(int count, String kind) {
    if (!isPolish) {
      final noun = switch (kind) {
        'light' => count == 1 ? 'light' : 'lights',
        'stop' => count == 1 ? 'stop' : 'stops',
        'bump' => count == 1 ? 'bump' : 'bumps',
        _ => count == 1 ? 'turn' : 'turns',
      };
      return '$count $noun';
    }
    final noun = switch (kind) {
      'light' => _polishNoun(count, 'światło', 'światła', 'świateł'),
      'stop' => _polishNoun(count, 'znak stop', 'znaki stop', 'znaków stop'),
      'bump' => _polishNoun(count, 'próg', 'progi', 'progów'),
      _ => _polishNoun(count, 'skręt', 'skręty', 'skrętów'),
    };
    return '$count $noun';
  }

  String stops(int count) {
    if (!isPolish) return '$count ${count == 1 ? 'stop' : 'stops'}';
    return '$count ${_polishNoun(count, 'postój', 'postoje', 'postojów')}';
  }

  String dayName(String code) {
    const en = {
      'Mon': 'Monday',
      'Tue': 'Tuesday',
      'Wed': 'Wednesday',
      'Thu': 'Thursday',
      'Fri': 'Friday',
      'Sat': 'Saturday',
      'Sun': 'Sunday',
    };
    const pl = {
      'Mon': 'Poniedziałek',
      'Tue': 'Wtorek',
      'Wed': 'Środa',
      'Thu': 'Czwartek',
      'Fri': 'Piątek',
      'Sat': 'Sobota',
      'Sun': 'Niedziela',
    };
    return (isPolish ? pl : en)[code] ?? code;
  }

  String dayShort(String code) {
    if (!isPolish) return code;
    const pl = {
      'Mon': 'Pon',
      'Tue': 'Wt',
      'Wed': 'Śr',
      'Thu': 'Czw',
      'Fri': 'Pt',
      'Sat': 'Sob',
      'Sun': 'Nd',
    };
    return pl[code] ?? code;
  }

  static String _polishNoun(int count, String one, String few, String many) {
    if (count == 1) return one;
    final last = count % 10;
    final lastTwo = count % 100;
    if (last >= 2 && last <= 4 && (lastTwo < 12 || lastTwo > 14)) return few;
    return many;
  }
}

String defaultLanguageCode(String deviceLocale) {
  final language = deviceLocale.split(RegExp('[-_]')).first.toLowerCase();
  return language == 'pl' ? 'pl' : 'en';
}

const _polish = <String, String>{
  'Back': 'Wstecz',
  'Done': 'Gotowe',
  'Home': 'Dom',
  'Work': 'Praca',
  'Start': 'Początek',
  'Destination': 'Cel',
  'Not set': 'Nie ustawiono',
  'Good morning': 'Dzień dobry',
  'Good afternoon': 'Miłego popołudnia',
  'Good evening': 'Dobry wieczór',

  'Start gliding': 'Zaczynamy',
  'Continue': 'Dalej',
  'Skip for now': 'Pomiń na razie',
  'Get there without\nthe stop-start.': 'Jedź płynnie,\nbez ciągłego stania.',
  'Glide looks for the route that keeps you moving, even when it is not the absolute fastest.':
      'Glide szuka trasy, która pozwala jechać płynnie — nawet jeśli nie jest bezwzględnie najszybsza.',
  'Save your\nusual places': 'Zapisz miejsca,\ndo których wracasz',
  'Add home and work so planning takes one tap.':
      'Dodaj dom i pracę, by planować codzienną trasę jednym dotknięciem.',
  'Add your Home address': 'Wpisz adres domu',
  'Add your Work address': 'Wpisz adres pracy',
  'How should Glide\nchoose a route?': 'Jak Glide ma\nwybierać trasę?',
  'Pick what matters most. You can change it anytime.':
      'Wybierz to, co jest dla Ciebie najważniejsze. Możesz to zmienić w każdej chwili.',
  'Keep me moving': 'Wolę jechać płynnie',
  'I prefer a steadier drive, even if it takes a few more minutes.':
      'Wolę spokojniejszy przejazd, nawet jeśli potrwa kilka minut dłużej.',
  'Get me there fastest': 'Chcę dotrzeć najszybciej',
  'I want the shortest time, even if traffic gets a little stop-start.':
      'Liczy się najkrótszy czas, nawet jeśli po drodze trzeba będzie częściej zwalniać.',

  'When driving in the city, what matters more to you?':
      'Jadąc po mieście, co jest dla Ciebie ważniejsze?',
  'Get there fastest': 'Dotrzeć najszybciej',
  'Shortest time, even if stop-start.': 'Najkrótszy czas, nawet przy częstym zatrzymywaniu.',
  'A mix of time and smooth driving.': 'Kompromis między czasem a płynnością jazdy.',
  'Steadier drive, even if a few minutes longer.':
      'Spokojniejsza jazda, nawet jeśli potrwa kilka minut dłużej.',
  'Pick what feels most like you. You can change this later.':
      'Wybierz to, co najbardziej do Ciebie pasuje. Możesz to później zmienić.',
  'How much do you dislike having to stop at red lights?':
      'Jak bardzo nie lubisz zatrzymywać się na czerwonych światłach?',
  'Not at all': 'Wcale',
  'I barely notice them.': 'Prawie ich nie zauważam.',
  'A little': 'Trochę',
  'I prefer fewer if possible.': 'Wolę ich mniej, jeśli to możliwe.',
  'Quite a lot': 'Dość mocno',
  'I try to avoid routes with many lights.':
      'Staram się unikać tras z wieloma światłami.',
  'A lot': 'Bardzo',
  'Stopping at lights really frustrates me.':
      'Zatrzymywanie się na światłach mnie naprawdę irytuje.',
  'Route A: 22 min, 14 lights + 3 stops.\nRoute B: 29 min, 4 lights + 1 stop.\nWhich would you choose?':
      'Trasa A: 22 min, 14 świateł + 3 stop.\nTrasa B: 29 min, 4 światła + 1 stop.\nKtórą wybierzesz?',
  'Strongly Route A': 'Zdecydowanie trasę A',
  'Save time — I accept more stops.': 'Oszczędzam czas — akceptuję więcej postojów.',
  'Slightly Route A': 'Raczej trasę A',
  'Lean toward saving time.': 'Skłaniam się ku oszczędności czasu.',
  'Slightly Route B': 'Raczej trasę B',
  'Lean toward fewer stops.': 'Skłaniam się ku mniejszej liczbie postojów.',
  'Strongly Route B': 'Zdecydowanie trasę B',
  'Fewer stops — extra time is fine.': 'Mniej postojów — dodatkowy czas mi nie przeszkadza.',
  'How much do speed bumps and rough road surfaces bother you?':
      'Jak bardzo przeszkadzają Ci progi zwalniające i nierówna nawierzchnia?',
  'They do not bother me.': 'Wcale mi nie przeszkadzają.',
  'I slow down but it is fine.': 'Zwalniam, ale to akceptuję.',
  'I try to avoid them.': 'Staram się ich unikać.',
  'They are genuinely annoying.': 'Szczerze mnie irytują.',
  'How do you feel about routes with lots of turns?':
      'Co myślisz o trasach z wieloma skrętami?',
  'I do not mind turns': 'Skręty mi nie przeszkadzają',
  'Turns do not bother me at all.': 'Skręty w ogóle mi nie przeszkadzają.',
  'Prefer fewer turns': 'Wolę mniej skrętów',
  'If the time difference is small.': 'Jeśli różnica w czasie jest niewielka.',
  'Dislike frequent turning': 'Nie lubię częstego skręcania',
  'I really prefer straighter routes.': 'Naprawdę wolę prostsze trasy.',

  'Your Glide': 'Twój Glide',
  'Route priority': 'Priorytet trasy',
  'Guidance style': 'Styl wskazówek',
  'Quiet': 'Tylko gdy trzeba',
  'Balanced': 'W sam raz',
  'Chatty': 'Często',
  'Appearance': 'Wygląd',
  'Auto': 'Jak w systemie',
  'Light': 'Jasny',
  'Dark': 'Ciemny',
  'Language': 'Język',
  'English': 'English',
  'Polish': 'Polski',
  'Saved places': 'Zapisane miejsca',
  'Saved places can be changed during route planning.':
      'Zapisane miejsca możesz zmienić podczas planowania trasy.',

  'Driving preferences': 'Preferencje jazdy',
  'Fine-tune how much each type of interruption affects your drive feel and route picks.':
      'Dopasuj, jak mocno każdy rodzaj przeszkody wpływa na odczucie jazdy i wybór trasy.',
  'Overall smoothness': 'Ogólna płynność',
  'How much stop-start friction should affect your routes':
      'Jak mocno postoje i przeszkody mają wpływać na wybór trasy',
  'Avoid red lights': 'Unikaj czerwonych świateł',
  'Avoid stop signs': 'Unikaj znaków stop',
  'Avoid speed bumps': 'Unikaj progów zwalniających',
  'Avoid frequent turns': 'Unikaj częstych skrętów',
  'Avoid slow traffic': 'Unikaj wolnego ruchu',
  'Reset to onboarding preferences': 'Przywróć ustawienia z onboardingu',
  'Low': 'Nisko',
  'Mild': 'Lekko',
  'Neutral': 'Neutralnie',
  'High': 'Wysoko',
  'Strong': 'Bardzo',

  'Finding your location...': 'Ustalam Twoją lokalizację…',
  'Current location': 'Twoja lokalizacja',
  'Current location (unavailable)': 'Lokalizacja jest niedostępna',
  'Saved place': 'Zapisane miejsce',
  'Move better.': 'Jedź po swojemu.',
  'From': 'Start',
  'To': 'Cel',
  'Use current location': 'Użyj bieżącej lokalizacji',
  'Pick on map': 'Wybierz na mapie',
  'Move the map to place the pin': 'Przesuń mapę, aby ustawić pinezkę',
  'Resolving address...': 'Ustalam adres…',
  'Could not resolve address.': 'Nie udało się ustalić adresu.',
  'Could not resolve address': 'Nie udało się ustalić adresu',
  'Confirm location': 'Potwierdź lokalizację',
  'Could not get your location.': 'Nie udało się ustalić Twojej lokalizacji.',
  'Enter destination': 'Wpisz miejsce docelowe',
  'Clear destination': 'Wyczyść cel',
  'Review best route': 'Zobacz najlepszą trasę',
  "View this week's flow": 'Zobacz rytm jazdy w tym tygodniu',
  'Checking...': 'Sprawdzam…',
  'Planning your route': 'Planuję trasę',
  'Loading route options': 'Wczytuję warianty trasy',
  'Comparing paths to your destination': 'Porównuję drogi do Twojego celu',
  'Checking live traffic': 'Sprawdzam natężenie ruchu',
  'Reading congestion along each route':
      'Analizuję korki na każdej trasie',
  'Analyzing drive feel': 'Oceniam odczucie jazdy',
  'Mapping stops, lights, bumps and turns':
      'Mapuję postoje, światła, progi i skręty',
  'Matching your preferences': 'Dopasowuję do Twoich preferencji',
  'Applying what matters most to you':
      'Uwzględniam to, na czym Ci najbardziej zależy',
  'Picking the smoothest route': 'Wybieram najpłynniejszą trasę',
  'Choosing the best calm option right now':
      'Szukam najspokojniejszej opcji na teraz',
  'Flowing now': 'Teraz jedzie się płynnie',
  'Waiting': 'Czekam na cel',
  'No route': 'Brak trasy',
  'It is also the fastest route available.':
      'To także najszybsza dostępna trasa.',
  'No meaningful traffic slowdowns expected.':
      'Nie przewidujemy większych spowolnień.',
  'Steady driving for most of the trip.':
      'Przez większość trasy jedziesz płynnie.',
  'Typical city driving with lights and turns.':
      'Typowa jazda miejska — światła i skręty po drodze.',
  'Frequent stops expected — still the best calm option right now.':
      'Sporo postojów, ale to nadal najspokojniejsza opcja teraz.',
  'Urban route with fewer stops.':
      'Trasa miejska z mniejszą liczbą postojów.',
  'BEST CHOICE NOW': 'NAJLEPSZY WYBÓR TERAZ',
  'Leave now.': 'Wyrusz teraz.',
  'WHY THIS ROUTE': 'DLACZEGO TA TRASA',
  'No time trade-off': 'Bez straty czasu',
  'A calmer trade-off': 'Spokojniej za kilka minut',
  'Hide route details': 'Ukryj szczegóły trasy',
  'How the score is calculated': 'Jak obliczamy wynik',
  'Glide weighs traffic, stops, lights, bumps and turns to estimate how often the drive will interrupt your momentum.':
      'Glide bierze pod uwagę natężenie ruchu, postoje, światła, progi i zakręty, by ocenić, jak często jazda straci płynność.',
  'Enter a destination to check the route': 'Wpisz cel, aby sprawdzić trasę',
  'No route for this trip': 'Nie znaleziono trasy dla tego przejazdu',
  'Try another start or destination.': 'Wybierz inny punkt startowy lub cel.',

  'No route loaded': 'Nie wczytano trasy',
  'Go back and choose a different trip.': 'Wróć i wybierz inny przejazd.',
  'Back to home': 'Wróć do ekranu głównego',
  'Smoother route': 'Płynniejsza trasa',
  'Easier drive': 'Spokojniejszy przejazd',
  'travel time': 'czas przejazdu',
  'smooth road': 'płynna droga',
  'drive feel': 'odczucie jazdy',
  'DRIVE FEEL': 'ODCZUCIE JAZDY',
  'What matters to you on this route':
      'To, na czym Ci zależy na tej trasie',
  'How this route feels': 'Jak będzie się jechało',
  'Glide weighs traffic, stops, lights, bumps and turns to estimate how the drive will feel. Items you care about most are highlighted.':
      'Glide bierze pod uwagę ruch, postoje, światła, progi i zakręty, by ocenić, jak będzie się jechało. Elementy, które są dla Ciebie najważniejsze, są wyróżnione.',
  'flow score': 'wynik płynności',
  'FLOW SCORE': 'WYNIK PŁYNNOŚCI',
  'slow patches': 'wolniejsze odcinki',
  'Steady traffic for the full route.':
      'Ruch powinien być płynny na całej trasie.',
  'About the same time, with more stop-and-go.':
      'Podobny czas, ale ruch będzie bardziej rwany.',
  'This one looks good': 'Ta trasa wygląda dobrze',
  'Best route right now': 'Najlepsza trasa w tej chwili',
  'distance': 'odległość',
  'Fastest': 'Najszybsza',
  'Smoothest': 'Najpłynniejsza',
  'Time first': 'Liczy się czas',
  'Recommended': 'Polecana',
  'Another option': 'Inna opcja',
  'Alternative': 'Alternatywa',
  'Start navigation': 'Rozpocznij nawigację',

  'Traffic': 'Ruch',
  'Smooth': 'Płynnie',
  'Slow': 'Wolniej',
  'Heavy': 'Duży ruch',
  'Open road': 'Droga bez utrudnień',

  'Route not loaded. Go back and tap Check route.':
      'Trasa nie została wczytana. Wróć i sprawdź trasę ponownie.',
  'Allow location in Settings > Glide > Location > While Using':
      'Włącz lokalizację: Ustawienia > Glide > Położenie > Gdy używam aplikacji',
  'GPS unavailable on this device.': 'GPS jest niedostępny na tym urządzeniu.',
  'A smoother route is available': 'Pojawiła się płynniejsza trasa',
  'Not now': 'Nie teraz',
  'Switch': 'Zmień trasę',
  'End trip': 'Zakończ przejazd',
  'Waiting for GPS...': 'Czekam na sygnał GPS…',
  'Turn on Location Services': 'Włącz usługi lokalizacji',
  'Allow location in Settings': 'Zezwól na lokalizację w Ustawieniach',
  'Location access is required': 'Dostęp do lokalizacji jest wymagany',
  'GPS signal unavailable': 'Brak sygnału GPS',
  'Continue on route': 'Jedź dalej wyznaczoną trasą',
  'You have arrived': 'Jesteś na miejscu',
  'Return to the route': 'Wróć na wyznaczoną trasę',

  'Arrived': 'Na miejscu',
  'Trip complete': 'Przejazd zakończony',
  'Trip ended early': 'Przejazd zakończony przed celem',
  'Trip ended before driving started': 'Przejazd zakończony przed rozpoczęciem jazdy',
  'No drive recorded.': 'Nie zarejestrowano jazdy.',
  'Smooth so far.': 'Na razie płynnie.',
  "We'll start tracking once you're moving.":
      'Rozpoczniemy śledzenie, gdy ruszysz z miejsca.',
  '{pct}% of route completed': 'Ukończono {pct}% trasy',
  'You covered {distance} in {time}.':
      'Pokonałeś {distance} w {time}.',
  'Ended with {distance} left.': 'Zakończono z pozostałymi {distance}.',
  "Couldn't load the route details for this drive.":
      'Nie udało się wczytać szczegółów tego przejazdu.',
  'Smooth drive.': 'To była płynna trasa.',
  'Not bad today.': 'Dziś jechało się całkiem dobrze.',
  'Rough in spots.': 'Miejscami było mniej płynnie.',
  'GLIDE SCORE': 'WYNIK GLIDE',
  'Saved about\n': 'Udało Ci się oszczędzić około\n',
  ' of stop-and-go.': ' jazdy w korku.',
  'Compared with the fastest route available.':
      'W porównaniu z najszybszą dostępną trasą.',
  'What happened': 'Jak przebiegła trasa',
  'Stops along the way': 'Postoje po drodze',
  'predicted': 'prognoza',
  'actual': 'rzeczywiste',
  'stopped': 'postój',
  'Forecast: {lights}, {stops}':
      'Prognoza: {lights}, {stops}',
  'Route expected about {predicted} stops; you stopped {actual} times for {total}.':
      'Trasa przewidywała około {predicted} postojów; zatrzymałeś się {actual} razy łącznie na {total}.',
  'About {predicted} stops as expected, {total} total.':
      'Około {predicted} postojów zgodnie z prognozą, łącznie {total}.',
  'Only {actual} stops for {total} — smoother than the {predicted} we expected.':
      'Tylko {actual} postoje przez {total} — płynniej niż przewidywane {predicted}.',
  'You stopped {actual} times for {total}.':
      'Zatrzymałeś się {actual} razy łącznie na {total}.',
  'No full stops detected along the way.':
      'Nie wykryto pełnych postojów po drodze.',
  'No stops predicted on this route.':
      'Na tej trasie nie przewidywano postojów.',
  'You stayed in free-flowing traffic for the whole drive.':
      'Przez cały przejazd udało Ci się utrzymać płynne tempo.',
  'Nice streak.': 'Dobra passa.',
  'How did that drive feel?': 'Jak ocenisz ten przejazd?',
  'This helps tune your routes.': 'To pomoże lepiej dopasować kolejne trasy.',
  'Good': 'Płynnie',
  'Rough': 'Nierówno',

  'Your week': 'Twój tydzień',
  'See when driving feels easiest': 'Sprawdź, kiedy jeździ Ci się najłatwiej',
  'Finish a few drives to see trends':
      'Ukończ kilka przejazdów, aby zobaczyć trendy',
  'One more drive and the chart will be ready':
      'Jeszcze jeden przejazd i wykres będzie gotowy',
  'Smoothness by day': 'Płynność według dni',
  'Best day this week': 'Najlepszy dzień w tym tygodniu',
  'Choppiest': 'Najmniej płynnie',
  'Slowest day this week': 'Najwolniejszy dzień w tym tygodniu',

  'Keep going my way': 'Jadę swoją drogą',
  'Updated route — finding a smoother way forward':
      'Zaktualizowano trasę — szukamy płynniejszej drogi',
  'Undo': 'Cofnij',
  'Recalculating…': 'Przeliczam trasę…',
  'Following your route': 'Jedziesz swoją trasą',
  'Detours': 'Objazdy',
  'Why did you leave the planned route?': 'Dlaczego zjechałeś z planowanej trasy?',
  'Heavy traffic': 'Korki',
  'Road closed': 'Droga zamknięta',
  'Shortcut I know': 'Znany skrót',
  'Errand / stop': 'Sprawy / postój',
  'Wrong turn': 'Zły skręt',
  'Other': 'Inne',
  'Take this way again?': 'Pojechać tą drogą ponownie?',
  'On this same trip, would you choose this detour again?':
      'Przy tej samej trasie, czy wybrałbyś ten objazd ponownie?',
  'Yes': 'Tak',
  'Sometimes': 'Czasami',
  'No': 'Nie',
  'Detour {n}': 'Objazd {n}',
  '{count} detours · {distance} · {time}': '{count} objazdy · {distance} · {time}',
  'Brief detour noted ({count}).': 'Krótki objazd ({count}).',
  'Re-center': 'Wyśrodkuj',
  "Bird's eye": 'Widok z góry',
  '3rd person': 'Widok z perspektywy',
  'North up': 'Północ u góry',
  'Heading up': 'Kierunek jazdy u góry',

  'Choose an origin or enable current location.':
      'Wybierz punkt startowy lub włącz bieżącą lokalizację.',
  'Location denied. Allow access in Settings, or pick a saved place as origin.':
      'Brak dostępu do lokalizacji. Włącz go w Ustawieniach albo wybierz zapisane miejsce jako punkt startowy.',
  'Waiting for GPS. Try again or pick a saved place as origin.':
      'Czekam na GPS. Spróbuj ponownie albo wybierz zapisane miejsce jako punkt startowy.',
  'No routes found for this trip.': 'Nie znaleziono trasy dla tego przejazdu.',
  'Cannot reach route server. Check your connection.':
      'Nie można połączyć się z serwerem tras. Sprawdź internet.',
  'Could not load routes. Try again.':
      'Nie udało się wczytać tras. Spróbuj ponownie.',
  'App security check failed. Reinstall with a debug build, or enable App Attest in Firebase.':
      'Błąd weryfikacji aplikacji. Zainstaluj wersję debug lub włącz App Attest w Firebase.',

  'avg speed': 'śr. prędkość',
  'median speed': 'mediana prędkości',
  'Speed along the route': 'Prędkość na trasie',
  'est. avg': 'śr. prognoza',
  'actual avg': 'śr. rzeczywista',
  'avg delta': 'różnica śr.',
  'est. median': 'med. prognoza',
  'actual median': 'med. rzeczywista',
  'median delta': 'różnica med.',
  'vs estimate': 'vs prognoza',
  'Right on the estimated time.': 'Dokładnie w prognozowanym czasie.',
  '{delta} longer than the {estimate} min estimate.':
      '{delta} dłużej niż prognozowane {estimate} min.',
  '{delta} faster than the {estimate} min estimate.':
      '{delta} szybciej niż prognozowane {estimate} min.',
  'Estimated {avg} avg · {median} median along this route.':
      'Prognoza: {avg} średnio · {median} mediana na tej trasie.',
  'Not enough speed samples to compare with the estimate.':
      'Za mało próbek prędkości, by porównać z prognozą.',
  'You drove close to the estimate — {avg} avg and {median} median.':
      'Jechałeś zgodnie z prognozą — {avg} średnio i {median} mediana.',
  'Slower than expected — {avg} avg ({avgDelta}) and {median} median ({medianDelta}).':
      'Wolniej niż prognoza — {avg} średnio ({avgDelta}) i {median} mediana ({medianDelta}).',
  'Faster than expected — {avg} avg ({avgDelta}) and {median} median ({medianDelta}).':
      'Szybciej niż prognoza — {avg} średnio ({avgDelta}) i {median} mediana ({medianDelta}).',
  'Mixed pace — {avg} avg ({avgDelta}), {median} median ({medianDelta}).':
      'Mieszane tempo — {avg} średnio ({avgDelta}), {median} mediana ({medianDelta}).',
  '{current} now · avg {median} · est {estimate}':
      '{current} teraz · śr. {median} · prognoza {estimate}',
};
