# Replay w edytorze DYOM

Zakładka Replay pokazuje lokalną bibliotekę powtórek. Każda nagrana próba jest zapisywana po zakończeniu, przy rozpoczęciu kolejnej próby lub przy normalnym zatrzymaniu zasobu. Odtwarzanie korzysta z wybranego zapisu i nie uruchamia serwera misji, AI ani nagranych akcji.

Nowe powtórki zapisują warianty pojazdów, skinów graczy i aktorów oraz broni wraz z identyfikatorami ich plików DFF i TXD. Broń w dłoni zmienia się razem z wyposażeniem postaci. Broń leżąca na ziemi lub w bagażniku zachowuje własny wygląd. Odtwarzacz korzysta z lokalnej pamięci podręcznej misji. Jeśli brakuje pliku lub nagranie powstało przed dodaniem obsługi wariantów, zobaczysz bazowy model GTA. Pliki modeli nie są dołączane do powtórki.

## Format v1 i przepływ danych

* `client/replay/recorder.lua` obsługuje zdarzenia rozpoczęcia i zakończenia misji. Odczytuje stan co 50 ms. Mapa uchwytów MTA na ID istnieje tylko podczas nagrywania. Limit to 15 minut, 60 tys. wpisów stanu lub 1000 ścieżek, sprawdzany po pełnej próbce. Po osiągnięciu limitu pozostaje początek nagrania.
* `data.lua` definiuje klip Lua z polami `version, duration, count, tracks, events, sounds, effects`. Czas jest w milisekundach od startu. Indeks ścieżki jest ID, 1 oznacza gracza lokalnego. Ścieżka ma pole `kind` oraz uporządkowane pełne stany zmian. Stan zawiera czas `t`, transformację, model, wnętrze, widoczność i pola zależne od typu. `vehicle` wskazuje ID ścieżki, `seat` numer miejsca. `hold` oznacza ostatnią identyczną próbkę. Dla modelu CJ pole `look` przechowuje ubrania, tkankę tłuszczową i umięśnienie. Kolejne próbki współdzielą ten sam wygląd do następnej zmiany. Pola `item`, `action` i `actionStart` opisują wyposażenie i animacje walki. Wpis `removed=true` kończy widoczność do kolejnego stanu. Do 4096 wpisów `{t,label}` opisuje cele, banery i śmierć gracza.
* `player.lua` wyszukuje stan binarnie dla każdej ścieżki, najpierw ustawia pojazdy, potem pasażerów. Przy skoku zwalnia miejsca. Interpolacja pomija przerwy ponad 500 ms, skoki ponad 30 m i zmiany wnętrza, modelu lub pojazdu. Kopie mają wyłączone kolizje. Podgląd postaci używa neutralnego oświetlenia preview_skin.fx, jeśli karta obsługuje shader. Krótkie powtórzenia tej samej próbki do 150 ms są wygładzane.
* `camera.lua` prowadzi kamerę lub obsługuje swobodny ruch. Po zniknięciu celu kamera wraca do gracza do czasu powrotu celu. `gui.lua` obsługuje panel, klawisze i oś czasu. Backspace zamyka podgląd, usuwa kopie i przywraca edytor.

## Próba ręczna w MTA:SA

1. Włącz debugscript 3. W menu głównym otwórz Powtórki. Nagrywanie jest domyślnie wyłączone. Włącz „Nagrywaj misje” i otwórz edytor (F7). Uruchom F3 misję z aktorem, obiektem i pojazdem. Zatrzymaj się na kilka sekund, rusz, wsiądź, wysiądź, zmień cel i zakończ próbę.
2. Wybierz Play replay. Sprawdź płynność, długość postoju, etykiety celów, wejście do auta oraz usunięcie aktora. Wstrzymaj spacją. PgDn i PgUp cofają i przesuwają o 5 s również na pauzie. Przejdź kilkakrotnie przez utworzenie i usunięcie auta. Sprawdź miejsce pasażera i brak duplikatów.
3. Home rozpoczyna od początku. Zmień prędkość klawiszami minus i znak równości. Tab przełącza cel. C włącza swobodną kamerę. Obracaj kamerę myszą lub strzałkami. WASD porusza kamerą, Q/E zmienia wysokość, lewy Shift przyspiesza, lewy Alt spowalnia. B przełącza pięciokrotne spowolnienie ruchu i obrotu kamery. M włącza lub wyłącza płynne rozpędzanie i hamowanie. Oba tryby działają niezależnie, także na pauzie. Rolka zmienia FOV od 15 do 100 stopni. H ukrywa panel Replay, czat, minimapę i HUD GTA. Ponowne H lub wyjście z odtwarzania przywraca zapisany stan. Sprawdź także koniec klipu.
4. Wyjdź Backspace w ruchu i na pauzie. Sprawdź kamerę, kursor, skróty, widoczność gracza i podglądy edytora. Uruchom kolejną próbę, sprawdź porażkę, śmierć i ponowienie. Wyłącz nagrywanie i potwierdź zachowanie poprzedniego klipu. Sprawdź usunięcie klipu i restart zasobu w trakcie odtwarzania.

5. Nagraj CJ-a z niestandardową sylwetką i ubraniem oraz scenę walki z aktorem. Porównaj oświetlenie obu postaci, ubranie i sylwetkę z misją. Cofnij na pauzie do momentu trafienia. Sprawdź FOV, wyjście z ukrytym panelem i przywrócenie kursora.

## Granice wierności

Zapisywane są dostępne klientowi postacie uczestników oraz streamowane pojazdy, aktorzy i obiekty zasobu w wymiarze gracza. Zniknięcie ze streamingu wygląda jak usunięcie. Krótkie zdarzenia między próbkami mogą zniknąć. Ponowne rozpoczęcie zamyka poprzednią próbę. Śmierć jest przybliżona pozą. Zniszczenie zamienia lokalną kopię pojazdu we wrak bez generowania eksplozji w świecie edytora. Cofnięcie przed ten moment odtwarza sprawny pojazd. Przy wsiadaniu i wysiadaniu Replay korzysta z zarejestrowanych pozycji kości. Starsze nagrania mogą zawierać tylko zmianę miejsca. Animacje ataku i trafienia są przybliżone, bez symulacji obrażeń i pocisków. Faza animacji po przewinięciu, kolory niestandardowe, modyfikacje aut, dźwięk, efekty, znaczniki, pogoda i fizyka nie są wiernie rekonstruowane. Otoczenie poza kopiami pozostaje światem edytora. Brakujące modele mogą powodować luki.

Przed zwiększeniem limitów warto zmierzyć pamięć i czas klatki w dużej misji kooperacyjnej. Następny krok to zapis fazy animacji i dokładniejsze zdarzenia dla krótkotrwałych elementów.

## Trasa gracza i cutscenka

Trasa bezpośrednio przed cutscenką rozpoczyna się po ustawieniu pierwszego kadru. W edytorze zaznaczenie „Finish the route before a following cutscene” nadal wymusza przejście trasy przed ujęciem. W importowanych misjach DYOM trasa legacyWalk bezpośrednio przed cutscenką korzysta z czasu tego ujęcia. Jeśli ujęcie jest krótsze niż trasa, kolejny cel przerywa marsz.

Do testu ustaw trasę, trzysekundową cutscenkę i kolejny cel. Sprawdź oba ustawienia opcji oraz pominięcie ujęcia. W Replay cofnij do początku oznaczonego „Cutscene”. Pozycja z ujęcia nie powinna wpływać na ruch przed nim. Replay zachowuje własną kamerę.

## Ruch i dźwięk

Na klientach z obsługą kwaternionów kości moduł skeleton.lua zapisuje orientacje i pozycje 32 punktów szkieletu uczestników i aktywnych NPC również w pojazdach (320 bajtów na próbkę oraz współrzędne miednicy). Próbki są pobierane po obliczeniu animacji przez GTA, z docelową częstotliwością 20 Hz. Odtwarzacz interpoluje pozycję bioder i odtwarza przesunięcia poszczególnych kości względem miednicy po obliczeniu obrotów. Przy pełnej pozie pomija dodatkowy cykl chodu. Bez tych funkcji korzysta z animacji bazowych i wiąże fazę kroku z przebytą odległością. Nagrane animacje nazwane korzystają z postępu udostępnianego przez MTA.

Moduł audio.lua korzysta z banków FEET i GENRL z lokalnej instalacji GTA SA. Jeżeli MTA nie zwróci dźwięku, używa zapasowego pliku WAV. Klip mieści do 8192 zdarzeń dźwiękowych. Limit równoczesnych dźwięków wynosi 24. Przewijanie wycisza poprzednie efekty i pomija zdarzenia z przeskoczonego odcinka.

Test w grze obejmuje marsz z zatrzymaniem, zmianę kierunku, trzymanie wyposażenia bez strzału i zniszczenie auta. Sprawdź ruch z boku w tempie 0,25×, pauzę podczas kroku, widoczność błysku i cofnięcie przed zniszczenie. Po ponownym przejściu przez moment zniszczenia sprawdź stan wraku oraz pojedynczy dźwięk.

## Efekty cząsteczkowe

Moduł effects.lua zapisuje czas, wnętrze i pozycję efektów. Podczas odtwarzania korzysta z natywnych cząsteczek GTA przez API MTA. Wybuchy pojazdów i pobliskie eksplozje są wizualne, bez ponownego zadawania obrażeń. Efekty przy tylnych kołach samochodów są przybliżane na podstawie prędkości, poślizgu, wody i materiału pod kołami. Obowiązuje limit 12 000 wpisów i 48 aktywnych elementów efektów.

Test w grze obejmuje przejazd po piasku, poślizg, strzały gracza i NPC oraz wybuch auta. Sprawdź pauzę, ponowne przejście przez moment wybuchu i wyjście z ukrytym HUD-em. Przewijanie usuwa aktywne elementy efektów. Krótkie błyski generowane przez silnik wygasają samodzielnie. Replay nie zapisuje stanu każdej cząsteczki ani losowości silnika.

## Synchronizacja w kooperacji

Strzał dodaje próbkę postaci z czasem błysku i dźwięku. Zniszczenie pojazdu zapisuje stan auta w chwili zdarzenia. Przy zmianie miejsc Replay zwalnia wszystkie zmieniane siedzenia przed przypisaniem pasażerów. Postacie w pojazdach zachowują numer miejsca, pozę i stan drive-by. Zapis oddaje stan widoczny na kliencie nagrywającym, włącznie z opóźnieniami sieci i ograniczeniami streamingu. W większych grupach rośnie koszt rejestracji szkieletów i szybciej można osiągnąć limit wpisów.

W próbie ręcznej nagraj dwóch uczestników i aktywnego NPC. Obserwuj w zwolnionym tempie pozycję rąk NPC w chwili błysku, następnie wejście uczestników do auta i zmianę miejsc. Cofnij na pauzie do tych samych momentów i porównaj pozycje.

## Drzwi i dokładność trasy

Replay zapisuje stopień otwarcia klapy bagażnika i czterech bocznych drzwi samochodów (indeksy MTA 1–5). Po ustawieniu pasażerów odtwarza kąty drzwi według czasu nagrania. Sprawdź wsiadanie i wysiadanie z obu stron oraz cofnięcie do chwili, gdy drzwi są uchylone. Natychmiastowe przeniesienie na siedzenie bez otwierania drzwi w misji pozostaje natychmiastowe.

Obiekty zachowują skalę we wszystkich trzech osiach. Między próbkami świata Replay dodatkowo zapisuje ruch lokalnego gracza lub jego pojazdu, jeśli od ostatniej próbki upłynęło co najmniej 15 ms. To może przyspieszyć osiągnięcie limitu wpisów. Przy dłuższych przerwach i dużych skokach pozycji odtwarzacz pomija interpolację. Sprawdź ciasny zakręt przy ogrodzeniu pieszo i za kierownicą w tempie 0,25×. Zmiany wbudowanej mapy GTA i zniszczenia przeszkód poza zasobem mogą nadal różnić się od stanu w misji.
## Lokalna biblioteka

Prywatne pliki klienta MTA `@dyom-replay-01.dyr` do `@dyom-replay-30.dyr` zawierają nagłówek DYR1 z datą, długością i sumą SHA-256 oraz dane klipu w JSON. Dane binarne szkieletu są kodowane w Base64. Każdy plik mieści do 64 MiB. Po zapełnieniu biblioteki nowe nagranie można odtworzyć z pamięci do rozpoczęcia kolejnego zapisu. Starsze zapisane klipy można usuwać z listy.

Nagraj dwie próby, uruchom zasób ponownie, wybierz starszą próbę i sprawdź przewijanie, ubranie CJ-a oraz drzwi auta. Zapis zachowuje dane Replay i podlega opisanym ograniczeniom odwzorowania sceny.

Podgląd bagażnika zapisuje przedmioty widoczne na kliencie nagrywającym wraz z położeniem względem pojazdu. Przewijanie odtwarza stan klapy i zawartości bez otwierania interfejsu bagażnika.

Replay zapisuje godzinę i pogodę ustawione przez misję oraz ich zmiany w trakcie rozgrywki. Wyjście z odtwarzania przywraca wcześniejszą godzinę, pogodę i tempo zegara. Starsze pliki zachowują zgodność i korzystają z bieżących warunków świata.

## Dźwięki misji w Replay

W zakładce Replay przycisk **Mission audio** włącza lub wyłącza muzykę, dźwięki celów oraz przestrzenne obiekty dźwiękowe. Podczas odtwarzania działa też klawisz **N**. Ustawienie dotyczy tej sesji klienta. Kroki, strzały, przeładowanie i silniki korzystają z osobnej ścieżki.

Nowe nagrania zapisują czas odtwarzania, głośność, pozycję i odnośnik do źródła. Pliki z pakietu misji są odczytywane z pamięci podręcznej klienta. Nagranie wymaga dostępnego źródła i możliwości przewijania dźwięku przez MTA. Źródła odtwarzane w przeglądarce, w tym YouTube, są pomijane.


## Nazwa misji od 0.9.1

Kolumna **Mission** pokazuje nazwę z chwili rozpoczęcia misji. Zaznacz nagranie, żeby zobaczyć pełną nazwę pod listą. Starsze pliki bez nazwy są oznaczone jako **Unknown**. Zachowaj starsze nagrania do porównań, a do sprawdzenia wysiadania i drive-by nagraj nową próbę.

## Sprawdzanie zapisów

Polecenie `/dyomreplays` sprawdza sumy kontrolne powtórek i szuka przerwanych
zapisów. Wynik pojawia się na czacie. Biblioteka oznacza wykryte uszkodzenia
jako „Unreadable replay”. Polecenie `/dyomreplays clean` w ciągu 60 sekund od
zakończenia kontroli usuwa tylko ponownie sprawdzone, niezmienione uszkodzone
nagrania. Pliki nieznanego formatu oraz pliki, których nie udało się odczytać,
pozostają na dysku. Możesz je sprawdzić osobno.
