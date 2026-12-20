# Widok z oczu w misjach MTA:SA DYOM

Włącz **Ustawienia → Widok z oczu** lub wpisz `/fpp`. Ponowne użycie komendy wyłącza opcję. Gra zapisuje wybór lokalnie. Domyślnie widok z oczu jest wyłączony. Kamera działa podczas misji, w tym testów z edytora.

W Mission Editorze otwórz **Mission → FPP Mode**. W menu Classic znajdziesz tę opcję w **Mission Menu**. **Player choice** pozostawia wybór graczom. **Force FPP** wymusza widok z oczu podczas testów, rozgrywki solo, co-opu i ponownego dołączenia. Komenda `/fpp` informuje wtedy o wymaganiu misji. Zakończenie misji przywraca osobisty wybór gracza. Starsze misje i DYOM Legacy pozostawiają graczom wybór.

## 1. Kamera piesza i skiny

[DyomView.head](client/view_settings.lua) odczytuje z aktualnego szkieletu głowę (8) i szyję (5). Odległość między nimi pozwala oszacować odsunięcie oczu. Dwa modele używające tego samego identyfikatora w różnych misjach mogą mieć inne proporcje. Dlatego pomiar jest wykonywany na bieżąco. Przy braku wiarygodnej pozycji głowy [kontroler FPP](client/first_person.lua) oddaje kamerę GTA. Przy braku pomiaru szyi korzysta z wartości domyślnej.

Ruch myszy jest wygładzany ze stałą czasową 14 ms. Obrót w FPP ma tę samą czułość przy rozglądaniu się, celowaniu i sterowaniu kierunkiem wyrzutni. Między powrotami kursora na środek gra zlicza różnice kolejnych pozycji myszy, żeby uniknąć zwielokrotnienia ruchu w obrębie jednej klatki. Pochylenie jest ograniczone do ±80°.

Na stojąco kamera pozostaje na osi postaci, nawet gdy animacja broni odchyla głowę na bok. Przy kucaniu uwzględnia pochylenie do przodu. Filtr pomija drobne zmiany wysokości oczu i resetuje się po zmianie modelu lub dużym skoku pozycji. Przy przeszkodzie kontroler skraca odsunięcie lub wraca do GTA.

Domyślne pole widzenia w FPP wynosi **120°**. Po włączeniu widoku z oczu suwak **Pole widzenia (FPP)** w ustawieniach pozwala wybrać kąt od 70° do 120°. Ten sam suwak znajdziesz w **Developer Tools → Camera Tools**. Gra zapisuje kąty osobno dla obu perspektyw. Wymuszone FPP korzysta z ustawienia FPP. Nowe ujęcie Freecam zaczyna od wybranej wartości, a zapisany kadr zachowuje własną.

Kontroler ukrywa głowę tylko podczas rysowania własnej postaci. Po przetworzeniu animacji w `onClientPedsProcessed` zeruje skalę kości 5–8, zachowując ich pozycje. Przywraca zapisane macierze w `onClientHUDRender` lub przy zwolnieniu kamery. Dzięki temu FPP nie wywołuje krwawienia przez `setPedHeadless` i nie zmienia efektów rzeczywistych obrażeń.

Bliższa płaszczyzna odcinania pozwala widzieć dłonie i deskę rozdzielczą. Po wyjściu kontroler przywraca zmienione ustawienia. [Ujęcia aktora i gracza](client/cutscene.lua) oraz podgląd w edytorze korzystają z tego samego pomiaru, ale zachowują filmowy kierunek, własny FOV i widoczną postać.

## 2. Przekazywanie kamery

- `dyom:started` rozpoczyna sesję także przy ponownym dołączeniu. `dyom:banner`, `dyom:ended` i zatrzymanie zasobu kończą obsługę.
- Kontroler przejmuje tylko zwykły widok własnej postaci lub zajmowanego pojazdu. Przed kolejnym zapisem sprawdza cel i ostatnią macierz. Jeśli widok przejął inny moduł lub serwer wskazał partnera, FPP zwalnia swoje ustawienia.
- Przerywniki, swobodna kamera, powtórki, warsztat, wymuszone trasy, interfejs z kursorem i strzelec pokładowy mają pierwszeństwo. Nagrywanie powtórki może działać dalej.
- [Bagażnik](client/vehicle_trunk.lua) przejmuje kamerę już przy żądaniu otwarcia. Po odrzuceniu żądania albo zakończeniu animacji powrotu FPP może się wznowić. Powalenie w trakcie zamykania pozostawia widok partnera.

## 3. Wsiadanie, jazda i wysiadanie

Kamera działa w samochodach typu `Automobile`, na motocyklach (`Bike`), rowerach (`BMX`) i quadach (`Quad`). Przy wsiadaniu i wysiadaniu śledzi ruch głowy w animacji GTA. Kierunek spojrzenia zależy od strony pojazdu i odległości od siedzenia. Po zakończeniu lub przerwaniu animacji kamera w ciągu 0,28 s dopasowuje się do aktualnej pozycji postaci. Samo naciśnięcie klawisza przy zamkniętym pojeździe nie przełącza perspektywy.

Podczas jazdy kamera korzysta z pozycji głowy na zajmowanym siedzeniu. Wygładzanie odbywa się względem pojazdu. Przy skręcie zmienia się kierunek patrzenia. Mysz pozwala rozglądać się w zakresie ±115°, działają też przyciski patrzenia na boki i do tyłu. Po 1,5 s bez ruchu myszy wzrok kierowcy wraca na drogę. Pasażer zachowuje wybrany kierunek.

Na okrągłym radarze GTA biała strzałka w FPP wskazuje kierunek patrzenia na piechotę, a w pojeździe kierunek jego przodu względem kamery. Działa też podczas drive-by.

Zmiana miejsca, przewrócenie auta, [drive-by](client/driveby.lua) i pozostałe typy pojazdów korzystają z kamery GTA. Ograniczenie wysokości według bryły pojazdu jest przybliżeniem. Niestandardowy dach lub nakrycie głowy mogą wymagać dodatkowego dostrojenia.

## 4. Walka

Przytrzymaj prawy przycisk myszy, żeby celować, i strzelaj lewym. Działają też własne przypisania sterowania w MTA. Przy zwykłej broni palnej kamera pozostaje w FPP podczas celowania, strzelania z biodra, przeładowania i strzelania zza osłony. Karabin snajperski, wyrzutnie rakiet i aparat zachowują własne widoki GTA. Po zmianie z takiej broni na zwykłą możesz dalej trzymać przycisk celowania.

Przy broni o ID 22–33 lub 38 celownik znajduje się na środku ekranu. Pięści, broń w ręku i celowanie korzystają z tej samej projekcji i pełnej rozdzielczości. FPP wyłącza rozmycie GTA i falowanie gorącego powietrza na czas działania własnej kamery. Podczas przeładowania kamera płynnie cofa się w stronę głowy, żeby zostawić miejsce na dłoń i broń.

- Cztery białe kreski otaczają środek widoku.
- Dwie bursztynowe kreski ostrzegają o przeszkodzie przy lufie lub braku wiarygodnej pozycji lufy.
- Błękitna kropka przez 0,15 s pokazuje przewidywany punkt końcowy strzału. Sama kropka nie potwierdza obrażeń.

W trybie kamery sterowanej przez skrypt GTA potrafi oddać strzał poziomo mimo pochylenia widoku. Dlatego [kontroler FPP](client/fpp_shots.lua) przejmuje spust przed wystrzałem. Sprawdza linię od środka widoku i drogę od lufy do wybranego punktu. Osłona na wysokości broni zatrzymuje pocisk. Efekt wystrzału i dźwięk odtwarzają się od razu u strzelca.

[Serwer](server/server_coop_combat.lua) sprawdza gracza, broń, zasięg, [szybkostrzelność](modules/fpp.lua) i amunicję. Za każdy zaakceptowany strzał odejmuje jeden nabój, również przy pudle. Zdarzenie `dyom:fppShot` informuje uczestników misji o strzale i obsługuje m.in. obiekty misji, reakcje AI, policję i powtórki.

Strzały FPP korzystają z reguł obrażeń aktorów, obiektów i pojazdów misji. Strzelba ma jeden punkt trafienia ze zwiększonymi obrażeniami. Ta obsługa nie symuluje obrażeń innych graczy, niszczenia zwykłych elementów mapy GTA ani pełnej animacji odrzutu.

## Weryfikacja

W katalogu głównym projektu uruchom z Lua 5.1 polecenie `for t in tests/*.lua; do lua5.1 "$t" || exit 1; done`. [Test FPP](tests/first_person.lua) wywołuje zdarzenia klienta z symulowanymi danymi MTA. Obejmuje również skrypty drive-by i bagażnika. [Testy kamer](tests/camera_path.lua) sprawdzają osobne proporcje aktora i gracza. [Menu](tests/gamemode_menu.lua) i [ustawienia](tests/view_settings.lua) sprawdzają przełączniki i zapis.

### Scenariusze do sprawdzenia w kliencie MTA

| Próba | Oczekiwany wynik |
| --- | --- |
| Zwykłe skiny, model z kapeluszem i własny DFF, zmiana skina w ruchu | Położenie oczu reaguje na model. Kamera nie pokazuje wnętrza głowy. Drugi gracz widzi pełną postać. |
| 30 i 60 FPS, FOV 70 i 120°, ruch WASD po obrocie o 90°, sprint, kucanie, schody, cienka ściana i zmiana wnętrza | Ruch odpowiada spojrzeniu. Kamera pozostaje po stronie gracza i nie ciągnie się za nim po teleportacji. |
| Intro, dwa kolejne ujęcia, bagażnik, powalenie podczas zamykania, ratunek i ponowne dołączenie | Ujęcia zachowują własny kadr. Widok partnera trwa do zwrócenia kontroli. |
| Sedan i SUV, kierowca i tylna kanapa, zakręt, drive-by i wysiadanie | Kamera podąża za siedzeniem. Rozglądanie nie wpływa na skręt. |
| Wsiadanie na Freewaya w Doherty, odjazd, zejście i przerwanie kolejnego wejścia | Widok pozostaje przy głowie postaci. Kamera nie przeskakuje za motocykl ani pod siedzenie. |
| Spacer bez obrażeń, spojrzenie w dół, obrót o 180° i kilka przełączeń `/fpp` | Brak rozprysków przy głowie i plam krwi na trasie. Po wyłączeniu FPP głowa jest widoczna. |
| M4, kilkukrotne wciśnięcie PPM, seria z PPM i bez, przeładowanie, wyjście zza osłony | Kamera pozostaje w FPP. Podczas przeładowania dłoń i magazynek mieszczą się przed kamerą, a po nim celownik wraca bez puszczania PPM. |
| PPM na nieruchomym celu, FOV 70 i 120°, HUD zwykły i kompaktowy | Cel pozostaje w środku po wciśnięciu i puszczeniu PPM bez skoku powiększenia. Radar zostaje na miejscu, a paski zdrowia podążają za postaciami. |
| Pięści → strzelba → pięści, najpierw w dół, potem na słup i pudełko przy krawędziach ekranu | Przy nieruchomej myszy radar, kadr i ostrość pozostają stałe. |
| Pełny magazynek, przeładowanie, ostatni nabój i zmiana na RPG | Licznik maleje po jednym naboju. RPG zachowuje własną obsługę rakiet i namierzanie. |
| AK-47 na dachu, pojedyncze strzały w dół w ulicę i w górę w ścianę, także w 2560×1080 | Porównać położenie celownika, ślady po pociskach i błękitną kropkę. Sprawdzić, czy płot za punktem trafienia w ziemię pozostaje cały. Przy obrocie kropka zostaje w miejscu strzału w świecie gry. |
| Pistolet i karabin na 3 i 30 m, następnie zza osłony, w solo i jako gość | Porównać punkt, ślady trafień i obrażenia u gospodarza. Sprawdzić brak trafień przez nieprzebijalną przeszkodę i brak podwójnych obrażeń. |
| Wyłączenie FPP, porażka, ponowienie, powtórka i zatrzymanie zasobu w trakcie celowania | Głowa, celownik i odległość odcinania wracają do poprzednich ustawień. |
