# Widok z oczu w misjach MTA:SA DYOM

Włącz **Ustawienia → Widok z oczu** lub wpisz `/fpp`. Ponowne użycie komendy wyłącza opcję. Wybór zapisuje się lokalnie i domyślnie jest wyłączony. W co-opie każdy gracz wybiera perspektywę niezależnie. Kamera działa podczas misji, w tym testów z edytora. Nie wymaga zmian w plikach misji ani w importerze Legacy.

## 1. Kamera piesza i skiny

[DyomView.head](client/view_settings.lua) odczytuje z aktualnego szkieletu głowę (8) i szyję (5). Odległość między nimi pozwala oszacować odsunięcie oczu. Dwa modele używające tego samego identyfikatora w różnych misjach mogą mieć inne proporcje. Dlatego pomiar jest wykonywany na bieżąco. Przy braku wiarygodnej pozycji głowy [kontroler FPP](client/first_person.lua) oddaje kamerę GTA. Przy braku pomiaru szyi korzysta z wartości domyślnej.

Mysz obraca widok, a pochylenie jest ograniczone do ±80°. Wygładzanie obejmuje wysokość względem postaci i resetuje się po zmianie modelu lub dużym skoku pozycji. Kontroler sprawdza drogę od postaci do głowy oraz przestrzeń przed oczami. Przy przeszkodzie skraca odsunięcie lub wraca do GTA. Pole widzenia pochodzi z istniejącego ustawienia 70–120°.

Głowa znika tylko lokalnie na czas aktywnego widoku. Bliższa płaszczyzna odcinania pozwala widzieć dłonie i deskę rozdzielczą. Po wyjściu kontroler przywraca zmienione ustawienia. [Ujęcia aktora i gracza](client/cutscene.lua) oraz podgląd w edytorze korzystają z tego samego pomiaru, ale zachowują filmowy kierunek, własny FOV i widoczną postać.

## 2. Przekazywanie kamery

- `dyom:started` rozpoczyna sesję także przy ponownym dołączeniu. `dyom:banner`, `dyom:ended` i zatrzymanie zasobu kończą obsługę.
- Kontroler przejmuje tylko zwykły widok własnej postaci lub zajmowanego samochodu. Przed kolejnym zapisem sprawdza cel i ostatnią macierz. Jeśli widok przejął inny moduł lub serwer wskazał partnera, FPP zwalnia swoje ustawienia.
- Przerywniki, swobodna kamera, powtórki, warsztat, wymuszone trasy, interfejs z kursorem i strzelec pokładowy mają pierwszeństwo. Nagrywanie powtórki może działać dalej.
- [Bagażnik](client/vehicle_trunk.lua) przejmuje kamerę już przy żądaniu otwarcia. Po odrzuceniu żądania albo zakończeniu animacji powrotu FPP może się wznowić. Powalenie w trakcie zamykania pozostawia widok partnera.

## 3. Kabina

Samochody typu `Automobile` korzystają z pozycji głowy na faktycznie zajmowanym siedzeniu. Wygładzanie odbywa się względem auta. Przy obrocie samochodu zmienia się kierunek patrzenia. Mysz pozwala rozglądać się w zakresie ±115°, działają też przyciski patrzenia na boki i do tyłu. Po 1,5 s bez ruchu myszy wzrok kierowcy wraca na drogę. Pasażer zachowuje wybrany kierunek.

Zmiana miejsca, przewrócenie auta, [drive-by](client/driveby.lua) i pozostałe typy pojazdów korzystają z kamery GTA. Ograniczenie wysokości według bryły pojazdu jest przybliżeniem. Niestandardowy dach lub nakrycie głowy mogą wymagać dodatkowego dostrojenia.

## 4. Walka

Dla broni 22–33 podczas celowania kontroler odczytuje `getPedTargetStart`, `getPedTargetEnd` i `getPedWeaponMuzzlePosition`. Punkt na ekranie pokazuje przewidywane przecięcie linii celowania ze światem. Rozrzut broni pozostaje po stronie gry. Kontroler nie tworzy pocisków i nie wysyła obrażeń. Nadal obowiązują reguły [walki w co-opie](client/coop_combat.lua).

Przeszkoda przy lufie, nieprawidłowa linia celowania, duże odchylenie rzeczywistego strzału lub cel poza ekranem przywracają widok GTA do puszczenia obu przycisków. Strzały bez celowania, walka wręcz, rzuty, lunety, wyrzutnie i aparat korzystają z widoku GTA podczas użycia.

## Weryfikacja

W katalogu głównym projektu uruchom z Lua 5.1 polecenie `for t in tests/*.lua; do lua5.1 "$t" || exit 1; done`. [Test FPP](tests/first_person.lua) wywołuje zdarzenia klienta z symulowanymi danymi MTA. Obejmuje również skrypty drive-by i bagażnika. [Testy kamer](tests/camera_path.lua) sprawdzają osobne proporcje aktora i gracza. [Menu](tests/gamemode_menu.lua) i [ustawienia](tests/view_settings.lua) sprawdzają przełączniki i zapis.

### Scenariusze do sprawdzenia w kliencie MTA

| Próba | Oczekiwany wynik |
| --- | --- |
| Zwykłe skiny, model z kapeluszem i własny DFF, zmiana skina w ruchu | Położenie oczu reaguje na model. Kamera nie pokazuje wnętrza głowy. Drugi gracz widzi pełną postać. |
| 30 i 60 FPS, FOV 70 i 120°, ruch WASD po obrocie o 90°, sprint, kucanie, schody, cienka ściana i zmiana wnętrza | Ruch odpowiada spojrzeniu. Kamera pozostaje po stronie gracza i nie ciągnie się za nim po teleportacji. |
| Intro, dwa kolejne ujęcia, bagażnik, powalenie podczas zamykania, ratunek i ponowne dołączenie | Ujęcia zachowują własny kadr. Widok partnera trwa do zwrócenia kontroli. |
| Sedan i SUV, kierowca i tylna kanapa, zakręt, drive-by i wysiadanie | Kamera podąża za siedzeniem. Rozglądanie nie wpływa na skręt. |
| Pistolet i karabin na 3 i 30 m, następnie zza osłony, w solo i jako gość | Porównać punkt, ślady trafień i obrażenia u gospodarza. Sprawdzić brak trafień przez nieprzebijalną przeszkodę i brak podwójnych obrażeń. |
| Wyłączenie FPP, porażka, ponowienie, powtórka i zatrzymanie zasobu w trakcie celowania | Głowa, celownik i odległość odcinania wracają do poprzednich ustawień. |
