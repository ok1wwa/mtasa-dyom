# Widok z oczu w misjach MTA:SA DYOM

Włącz **Ustawienia → Widok z oczu** lub wpisz `/fpp`. Ponowne użycie komendy wyłącza opcję. Gra zapisuje wybór lokalnie. Domyślnie widok z oczu jest wyłączony. Kamera działa podczas misji, w tym testów z edytora.

W Mission Editorze otwórz **Mission → FPP Mode**. W menu Classic znajdziesz tę opcję w **Mission Menu**. **Player choice** pozostawia wybór graczom. **Force FPP** wymusza widok z oczu podczas testów, rozgrywki solo, co-opu i ponownego dołączenia. Komenda `/fpp` informuje wtedy o wymaganiu misji. Zakończenie misji przywraca osobisty wybór gracza. Starsze misje i DYOM Legacy pozostawiają graczom wybór.

## 1. Kamera piesza i skiny

[DyomView.head](client/view_settings.lua) odczytuje z aktualnego szkieletu głowę (8) i szyję (5). Odległość między nimi pozwala oszacować odsunięcie oczu. Dwa modele używające tego samego identyfikatora w różnych misjach mogą mieć inne proporcje. Dlatego pomiar jest wykonywany na bieżąco. Przy braku wiarygodnej pozycji głowy [kontroler FPP](client/first_person.lua) oddaje kamerę GTA. Przy braku pomiaru szyi korzysta z wartości domyślnej.

Ruch myszy jest wygładzany na piechotę i w pojeździe ze stałą czasową 20 ms. Podczas celowania wynosi 18 ms. Między powrotami kursora na środek gra zlicza różnice kolejnych pozycji myszy, żeby uniknąć zwielokrotnienia ruchu w obrębie jednej klatki. Pochylenie jest ograniczone do ±80°. Osobny filtr wygładza ruch głowy względem postaci we wszystkich trzech osiach i resetuje się po zmianie modelu lub dużym skoku pozycji. Kontroler sprawdza drogę od postaci do głowy oraz przestrzeń przed oczami. Przy przeszkodzie skraca odsunięcie lub wraca do GTA.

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

Przy celowaniu z broni o ID 22–33 lub 38 celownik znajduje się na środku ekranu. GTA kieruje linię celowania do punktu położonego na 53% szerokości i 40% wysokości obrazu. Kontroler kompensuje to przesunięcie przy obrocie i pochyleniu kamery. Od chwili wybrania takiej broni kamera korzysta z tego samego kadru przed wciśnięciem PPM, podczas celowania i po jego zakończeniu. Przy FOV 120° kadr nadal wymaga przeskalowania obrazu świata. Opcjonalny shader ogranicza rozmycie przy skalowaniu obrazu świata przed narysowaniem HUD. [Etykiety i paski zdrowia](client/view_settings.lua) uwzględniają ten sam kadr.

Podczas celowania postać obraca się w kierunku celownika. Kontroler mierzy odległość do pierwszej przeszkody na linii wzroku i koryguje kierunek broni względem lufy o maksymalnie 6° na każdej osi. Pomija tę korektę, gdy przeszkoda znajduje się bliżej niż metr przed lufą. Podczas przeładowania kamera płynnie cofa się w stronę głowy, żeby zostawić miejsce na dłoń i broń. Celownik wraca po przeładowaniu.

Przy patrzeniu prawie pionowo w dół kamera ogranicza pochylenie, żeby uniknąć odwrócenia obrazu. Jeśli karta graficzna nie pozwala utworzyć lub odświeżyć kopii obrazu, widok pozostaje bez przybliżenia, a celownik wraca do pozycji wskazanej przez GTA.

- Cztery białe kreski otaczają przewidywany punkt trafienia. Pusty środek ułatwia celowanie z daleka.
- Dwie bursztynowe kreski ostrzegają o przeszkodzie przy lufie lub braku wiarygodnego punktu na ekranie.
- Błękitna kropka przez 0,15 s pokazuje punkt końcowy strzału po uwzględnieniu korekty DYOM. Może pojawić się na przeszkodzie lub w miejscu, do którego doleciał pocisk. Samo jej pojawienie się nie potwierdza obrażeń.

GTA obsługuje spust, amunicję i przeładowanie. Przy pochylonej kamerze [obsługa strzałów FPP](client/fpp_shots.lua) wyznacza punkt na linii wzroku w zasięgu broni i sprawdza tor od lufy do tego punktu. Osłona na wysokości broni zatrzymuje strzał. Gdy silnik zaliczył trafienie w ten sam cel, DYOM zostawia je bez zmian. Korekta trafień dotyczy aktorów, obiektów i pojazdów misji. Korzysta z [reguł walki w co-opie](client/coop_combat.lua). Amunicja ubywa tylko raz.

Skrypty Lua nie zmieniają fizycznego toru już wystrzelonego pocisku GTA. Natywny ślad pocisku lub efekt na ścianie może pozostać poziomy. Przy korekcie DYOM wyznacza jeden punkt trafienia, także dla strzelby. Korekta nie obejmuje obrażeń innych graczy.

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
| AK-47 na dachu, pojedyncze strzały w dół w ulicę i w górę w ścianę, także w 2560×1080 | Porównać położenie celownika, ślady po pociskach i błękitną kropkę. Pochylenie broni podąża za widokiem. Przy obrocie kropka zostaje w miejscu strzału w świecie gry. |
| Pistolet i karabin na 3 i 30 m, następnie zza osłony, w solo i jako gość | Porównać punkt, ślady trafień i obrażenia u gospodarza. Sprawdzić brak trafień przez nieprzebijalną przeszkodę i brak podwójnych obrażeń. |
| Wyłączenie FPP, porażka, ponowienie, powtórka i zatrzymanie zasobu w trakcie celowania | Głowa, celownik i odległość odcinania wracają do poprzednich ustawień. |
