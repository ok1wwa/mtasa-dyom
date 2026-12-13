# Replay w edytorze DYOM

W zakładce Replay można wyłączyć domyślne nagrywanie, odtworzyć ostatnią próbę lub ją usunąć. Klip pozostaje w pamięci klienta do zastąpienia kolejną nagraną próbą, usunięcia albo zatrzymania zasobu. Odtwarzanie nie uruchamia serwera misji, AI ani nagranych akcji.

## Format v1 i przepływ danych

* `client/replay/recorder.lua` obsługuje zdarzenia rozpoczęcia i zakończenia misji. Odczytuje stan co 100 ms. Mapa uchwytów MTA na ID istnieje tylko podczas nagrywania. Limit to 15 minut, 60 tys. wpisów stanu lub 1000 ścieżek, sprawdzany po pełnej próbce. Po osiągnięciu limitu pozostaje początek nagrania.
* `data.lua` definiuje klip Lua z polami `version, duration, count, tracks, events`. Czas jest w milisekundach od startu. Indeks ścieżki jest ID, 1 oznacza gracza lokalnego. Ścieżka ma pole `kind` oraz uporządkowane pełne stany zmian. Stan zawiera czas `t`, transformację, model, wnętrze, widoczność i pola zależne od typu. `vehicle` wskazuje ID ścieżki, `seat` numer miejsca. `hold` oznacza ostatnią identyczną próbkę. Wpis `removed=true` kończy widoczność do kolejnego stanu. Do 4096 wpisów `{t,label}` opisuje cele, banery i śmierć gracza.
* `player.lua` wyszukuje stan binarnie dla każdej ścieżki, najpierw ustawia pojazdy, potem pasażerów. Przy skoku zwalnia miejsca. Interpolacja pomija przerwy ponad 500 ms, skoki ponad 30 m i zmiany wnętrza, modelu lub pojazdu. Kopie mają wyłączone kolizje.
* `camera.lua` prowadzi kamerę lub obsługuje swobodny ruch. Po zniknięciu celu kamera wraca do gracza do czasu powrotu celu. `gui.lua` obsługuje panel, klawisze i oś czasu. Backspace zamyka podgląd, usuwa kopie i przywraca edytor.

## Próba ręczna w MTA:SA

1. Włącz debugscript 3. Otwórz edytor (F7), wybierz Replay i sprawdź stan nagrywania. Uruchom F5 misję z aktorem, obiektem i pojazdem. Zatrzymaj się na kilka sekund, rusz, wsiądź, wysiądź, zmień cel i zakończ próbę.
2. Wybierz Play replay. Sprawdź płynność, długość postoju, etykiety celów, wejście do auta oraz usunięcie aktora. Wstrzymaj spacją. PgDn i PgUp cofają i przesuwają o 5 s również na pauzie. Przejdź kilkakrotnie przez utworzenie i usunięcie auta. Sprawdź miejsce pasażera i brak duplikatów.
3. Home rozpoczyna od początku. Zmień prędkość klawiszami minus i znak równości. Tab przełącza cel. C włącza swobodną kamerę. Użyj WASD, Q/E, strzałek i lewego Shift. Sprawdź także koniec klipu.
4. Wyjdź Backspace w ruchu i na pauzie. Sprawdź kamerę, kursor, skróty, widoczność gracza i podglądy edytora. Uruchom kolejną próbę, sprawdź porażkę, śmierć i ponowienie. Wyłącz nagrywanie i potwierdź zachowanie poprzedniego klipu. Sprawdź usunięcie klipu i restart zasobu w trakcie odtwarzania.

## Granice wierności

Zapisywane są dostępne klientowi postacie uczestników oraz streamowane pojazdy, aktorzy i obiekty zasobu w wymiarze gracza. Zniknięcie ze streamingu wygląda jak usunięcie. Krótkie zdarzenia między próbkami mogą zniknąć. Ponowne rozpoczęcie zamyka poprzednią próbę. Śmierć i wrak są przybliżone pozą i uszkodzeniem paneli. Wejście do auta jest zmianą miejsca bez pełnej animacji. Faza animacji po przewinięciu, kolory niestandardowe, modyfikacje aut, dźwięk, efekty, znaczniki, pogoda i fizyka nie są wiernie rekonstruowane. Otoczenie poza kopiami pozostaje światem edytora. Brakujące modele mogą powodować luki.

Przed zwiększeniem limitów warto zmierzyć pamięć i czas klatki w dużej misji kooperacyjnej. Następny krok to zapis fazy animacji i dokładniejsze zdarzenia dla krótkotrwałych elementów.
