# Audyt Combat AI 0.9.7

[Plan źródłowy, 14 stron](DYOM-0.9.7-Combat-AI.pdf) · [Wyniki i instrukcja prób w MTA](Combat-AI-0.9.7.md)

Numeracja odpowiada kolejności 68 wierszy w tabelach etapów 01–05. Punktem wyjścia do ponownej kontroli był commit `5bf15dc`. Tabele opisują stan po poprawkach. Wiersze oznaczone jako zamiennik, pominięcie lub ograniczenie wynikają z decyzji w PDF. Etapy wydania i pomiary na komputerach graczy pozostają otwarte.

Główne pliki to [pętla aktorów](../client/actors.lua), [taktyka](../client/combat_tactics.lua), [synchronizacja](../server/server_ped_sync.lua), [misja](../server/server.lua) i [import](../server/server_legacy.lua). Nazwy testów odnoszą się do [katalogu tests](../tests) i pomijają rozszerzenie `.lua`. Testy kodu klienta symulują interfejs MTA. Zaliczenie próby oznacza zgodność decyzji i komend Lua. Ostateczny efekt animacji, fizyki i synchronizacji wymaga gry.

## 01. Podstawy, strony 4–5

| Nr | Sprawdzone wymaganie | Wynik i miejsce weryfikacji |
| --- | --- | --- |
| A1 | Wspólna ścieżka taktyczna i Legacy | `fight` wywołuje `C.melee` lub `C.gunfight`. Usunięto `attack`. Test combat_weapons. |
| A2 | Czas następnego ciosu | Enhanced używa `st.nextSwing` dla każdej broni białej. Test combat_weapons. |
| A3 | Policja | `wanted_ai.lua` przekazuje 1700 ms. Test combat_weapons. |
| A4 | Wskazany gracz | Pierwszeństwo wśród widocznych graczy, również przy stożku. Ściana nadal zasłania wyznaczony cel. Test combat_review. |
| A5 | Bezpośrednie zagrożenie | Trafiający gracz lub NPC otrzymuje mnożnik odległości 0,5. Alarm od kolegi nie daje tej premii. Testy combat_groups i combat_review. |
| A6 | Zmiana celu | Serwer utrzymuje dostępnego gracza przez 6 s. Widoczny NPC ma minimum 2 s i próg zmiany 30%. Testy host_sync i combat_groups. |
| A7 | Reakcja | `C.engage` ustala 300–800 ms przy wykryciu. Zmiana celu kasuje komendę strzału. Testy combat_weapons i combat_groups. |
| A8 | Przeszkody | `C.lineOfFire` i `C.safeShot` uwzględniają auto celu, pojazd strzelca i sojusznika. Testy enemy_ai i combat_groups. |
| A9 | Wysokość i odległość | `C.reachable` dopuszcza 2 m w górę i 4 m w dół. Zasięg ciosu wynosi 2,3 m w 3D. Testy enemy_ai i combat_weapons. |
| A10 | Utrata widoczności | W tym samym kroku znikają celowanie i ogień, także w pojeździe. Testy combat_review i combat_weapons. |
| A11 | Import i kolejność zadań | Promienie 45/60 m, grupy, flagi trasy i zachowania w `actorTraits`. Test combat_legacy na rekordach po dekodowaniu. |
| A12 | Brak amunicji | Pięści z ograniczeniem posterunku lub 8 m od kotwicy Legacy. Testy combat_groups i combat_weapons. |

## 02. Profile broni, strony 5–7

| Nr | Sprawdzone wymaganie | Wynik i miejsce weryfikacji |
| --- | --- | --- |
| B1 | Jedno sterowanie na krok | `resolve` zbiera przyciski pieszej walki w `beginControls` i stosuje je w `commitControls`. Osobne pozostają krótkie zwolnienia skoku i kucania. |
| B2 | Pierwszy cios | 400–800 ms od wejścia w zasięg przy pojedynku. Dla grupy dochodzi przesunięcie z C3. Test combat_weapons. |
| B3 | Rytm ciosów | Pięść 700–1100, nóż 900–1300, kij 1100–1600 ms. Terminy mieszczą się na siatce 200 ms. Test combat_weapons. |
| B4 | Koniec zamachu | Zamiennik z PDF. Pojedynczy impuls i wykrycie trafienia przez zdarzenie obrażeń. GTA może dokończyć animację. |
| B5 | Piła | Zapowiedź 600–900 i faza aktywna 500–800 ms. Zachowane też przy mieszanej grupie. Testy combat_weapons i combat_review. |
| B6 | Ruch piły | Do 18° na krok i chód bez sprintu w fazie aktywnej. Test combat_weapons. |
| B7 | Odpoczynek piły | Po trafieniu 1–1,5 s, po pudle 1,5–2 s. Ponowne wykrycie nie skraca odpoczynku. Testy combat_weapons i combat_review. |
| B8 | Kontakt piły | Liczniki oraz odstęp 250 ms na parę, w tym piła gracza i przekazywanie obrażeń gościa. Testy combat_weapons i coop_runtime. |
| B9 | Broń palna | Pojedyncze strzały, krótkie serie SMG i bazowe przerwy M4 400–1200 ms. Styl i osłanianie grupy modyfikują tempo. Test combat_weapons. |
| B10 | Strzelba | Po nagraniach z Legacy zmieniono regułę 12/3 m z planu. Shotgun, Sawed-Off i Combat Shotgun otwierają ogień odpowiednio do 22, 16 i 25 m. Test combat_weapons. |
| B11 | Snajper | Zamiennik z PDF. Strzela do granicy promienia i pozostaje na pozycji po utracie widoku. Testy combat_weapons i combat_review. |
| B12 | Profil w edytorze | Zgodnie z PDF pominięto osobny wybór profilu. `C.profile` dobiera go po ID, styl zmienia parametry. |
| B13 | Profil po imporcie | Wspólna tabela broni. Test combat_legacy zachowuje ID piły i karabinu snajperskiego. |
| B14 | Obrażenia misji | Edytor zachowuje 0,5. Po kolejnej próbie w Legacy mnożnik importu zmniejszono do 0,25. Odporność działa też na chronionym aktorze. Testy combat_legacy, combat_debug, combat_weapons i friendly_ai. |

## 03. Grupy i NPC, strony 7–9

| Nr | Sprawdzone wymaganie | Wynik i miejsce weryfikacji |
| --- | --- | --- |
| C1 | Kolejka na każdy cel | `C.allocate` odbudowuje `C.slots` na hoście co krok. Test combat_groups. |
| C2 | Limity i oczekiwanie | Auto daje 2–3 miejsca, a grupom bez broni od 6 i 12 osób odpowiednio 4 i 5. Jedna piła na cel. Oczekiwanie w odległości 4–6 m lub 2,5–4 m dla dużych grup bez broni. Testy combat_groups i combat_melee. |
| C3 | Rozsunięcie zamachów | Wspólny start i przesunięcia o połowę i jedną trzecią odstępu, z rozdzieleniem kolizji na siatce 200 ms. Po 100 prób pięści, noża i kija w combat_review. |
| C4 | Zwolnienie miejsca | Zmiana celu, śmierć, oddalenie, powalenie lub koniec tury zwalniają miejsce. Przy zwykłych ciosach tura kończy się po dwóch trafieniach lub po 3 s od pierwszego zamachu. Testy combat_groups i combat_melee. |
| C5 | Podział celów | `frame.load` dolicza 2 m za przypisanego strzelca. Serwer rozdziela graczy. Testy combat_groups, combat_review i host_sync. |
| C6 | Odstęp osłon | `C.spotTaken` pilnuje odstępu 1,8 m od zarezerwowanych miejsc. |
| C7 | Osłanianie ruchu | `rhythm` jednorazowo skraca trwającą przerwę, gdy kolega biegnie do osłony. Test combat_groups. |
| C8 | Sojusznik na linii strzału | `C.safeShot` blokuje ogień i przerywa serię. Test combat_groups. |
| C9 | Krok w bok | Po 1,5 s blokady `stepAside` sprawdza miejsce 1,5–3 m z boku. Test combat_groups. |
| C10 | Przeładowanie | Pusty magazynek kolegi do 10 m jednorazowo opóźnia serię o 400 ms. Test combat_groups. |
| C11 | Frakcje | Trzy grupy, sojusznik, neutralny i przełącznik rywalizacji w `D.hostile`. Test combat_groups. |
| C12 | Indywidualne zagrożenie | Ostatni bezpośredni napastnik zapamiętany dla konkretnej ofiary. Test combat_groups. |
| C13 | Gracz i NPC | Po wyborze gracza wśród graczy obowiązuje wspólna skala odległości, obciążenia i odwetu. Test combat_review. |
| C14 | Powrót do zadań | Patrol, ruch z sekwencji, posterunek i eskorta. Testy combat_groups, combat_review, actor_sequence i actor_queue. |
| C15 | Role i rywale Legacy | Zachowania edytora i flagi DYOM 8.1. Testy combat_legacy i follower_vehicles. |
| C16 | Zmiana właściciela kolejki | Zgodnie z PDF pominięto migrację. Przydział pozostaje na hoście. Test host_sync. |

## 04. Taktyka i osobowość, strony 9–11

| Nr | Sprawdzone wymaganie | Wynik i miejsce weryfikacji |
| --- | --- | --- |
| D1 | Droga i ochrona | `C.findCover` sprawdza drogę, poziomy 0,65 i 1,55 m, punkt wychylenia i jego odległość od posterunku. Testy enemy_ai i combat_review. |
| D2 | Rezerwacja | `C.claims` działa również podczas schowania za ścianą. Śmierć, zniszczenie, przerwanie zadania i utrata osłony zwalniają miejsce. Testy combat_groups i combat_review. |
| D3 | Zmiana osłony | Pierwsza nieudana kontrola uruchamia wymianę. Brak postępu przez 3 s wyklucza zablokowany punkt z kolejnego szukania. Jedno szukanie na 200 ms. Test combat_groups. |
| D4 | Pamięć | Style mają 3, 6, 4,5 lub 5 s pamięci. Czas alarmu stożka pozostaje osobny. Testy combat_groups i combat_review. |
| D5 | Odgłos strzału | Granice 6, 30 i 45 m sprawdzone razem z punktem tuż poza zasięgiem. Test combat_review. |
| D6 | Powrót do roli | `resume` wraca do patrolu, posterunku lub prowadzącego. Testy combat_review i combat_groups. |
| D7 | Ukryty gracz | Grupa dostaje zapis pozycji z chwili obserwacji albo strzału. Sama zmiana współrzędnych za ścianą nie aktualizuje pamięci. Testy combat_review i combat_groups. |
| D8 | Cztery style | `C.styles` reguluje osłony, szarże, podejście, pauzy i wyjście na cios niezależnie od roli. Testy combat_settings i combat_groups. |
| D9 | Wspierający Ally Hold | Podczas starcia korzysta z osłon wokół gracza. Serwer pozwala mu odejść od posterunku, po walce klient kieruje go z powrotem. Testy combat_settings i combat_groups. |
| D10 | Blok i unik | Zamiennik z PDF. Jedna próba `aim_weapon` i `jump` dla defensywnego aktora z pięściami. Test combat_review sprawdza przyciski. Silnik nie gwarantuje bloku. |
| D11 | Legacy | Brak morale dla zachowania Legacy i importu. Bez szerokiego flankowania. Testy combat_review i combat_legacy. |
| D12 | Granice odwrotu | `prepareJob` ogranicza odwrót promieniem ataku od punktu startowego oraz promieniem posterunku dla strażników. Testy combat_groups i combat_review. |
| D13 | Morale | Defensywny lub wspierający aktor poniżej 30% zdrowia po utracie co najmniej połowy grupy szuka osłony. Wraca po 6 s bez zagrożenia. Test combat_groups. |

## 05. Edytor, Co-op i wydanie, strony 11–13

| Nr | Sprawdzone wymaganie | Wynik i miejsce weryfikacji |
| --- | --- | --- |
| E1 | Classic i Enhanced | Tryb całej misji. Classic pomija fazy, kolejki i style. Testy combat_settings, combat_weapons i combat_groups. |
| E2 | Ustawienia | Oba edytory oferują Auto lub 1–6 miejsc. Pozostają celność i styl. Zgodnie z PDF pominięto osobne pola reakcji, serii, osłon i morale. Testy classic_menu i editor_actor_panel. |
| E3 | Własny styl | Przetrwa zapis Classic i działa ponownie w Enhanced. Testy combat_settings i actor_pickup. |
| E4 | Brakujące pola Legacy | Domyślny styl zbalansowany, morale wyłączone. Konwersja w pamięci. Test combat_legacy. Oryginalne próbki pozostają do sprawdzenia. |
| E5 | Sterowanie Co-op | Zachowano stałego właściciela i serwerowy kanał obrażeń gościa. PDF pomija dodatkowy przydział. Testy host_sync i coop_runtime. |
| E6 | Rozłączenie | Wyjście gościa nie przenosi stanu. Wyjście hosta kończy sesję. PDF pomija migrację. Test host_sync obejmuje odejście gościa. |
| E7 | Spóźnione aktualizacje | Serwer odrzuca `pedSaw` i `pedHandover` od niewłaściwego klienta. Test host_sync. |
| E8 | Jednokrotne obrażenia | Anulowanie kopii hosta i pojedyncze zastosowanie trafienia gościa na serwerze. Testy coop_runtime i combat_weapons. |
| E9 | Diagnostyka | [Nakładka](../client/combat_debug.lua) pokazuje stan, cel, rolę, czas i miejsca. `/dyomsyncdebug` pozostaje osobno. Test combat_debug. |
| E10 | 20, 50 i 100 NPC | Zmierzono p95 pętli Lua i wywołania widoczności. [Dane CSV](combat-benchmark.csv) i [skrypt](../tests/compare_combat.py). P95 klatki i przepustowość na żywo wymagają klienta MTA. |
| E11 | Podział pracy | 2–4 grupy wyszukiwania NPC. Aktualny cel i sterowanie sprawdzane co krok. Testy combat_benchmark i combat_groups. |
| E12 | Walka poza kadrem | Ograniczenie silnika. Obowiązuje streaming i próg usypiania 140 m dla pieszych. Zachowano wyjątki serwera dla pojazdów, aktorów przyklejonych i scen. Test host_sync. |
| E13 | Kolejność wydania | Gałąź robocza do prób. Beta balansu, beta Co-op i kandydat do wydania pozostają przed publikacją. Przy regresji powtórzyć tę samą misję w Classic. |

## Kryteria odbioru i kolejność prac ze stron 13–14

Osiem kroków wdrożenia odpowiada kolejno E9–E10, A1–B14, B5–B8, C1–C5 i C12–C13, D3 i D7 oraz C9, D8 i E1–E3, D10 i D12–D13 oraz C10, E11 i E13. Wykonano próby pojedynków, 20 powtórzeń na profilowane ID broni, walki 10 na 10, trzech frakcji z neutralnym NPC, pięciu pił przeciw dwóm graczom, utraty celu, wznowienia zadań i przydziału 30 aktorów dla czterech graczy w symulacji Lua. Przejście celów, ponowienia i podnoszenie przedmiotów sprawdzają także actor_pickup i retry.

Serwer MTA uruchomił i ponownie uruchomił zasób bez błędów skryptów. Próby na docelowym kliencie 1.6, połączona sesja czteroosobowa, pomiary klatek i sieci oraz dobór końcowych limitów wydajności i balansu pozostają do wykonania. [Scenariusze do rozegrania](Combat-AI-0.9.7.md#próby-wymagające-klienta-mta).
