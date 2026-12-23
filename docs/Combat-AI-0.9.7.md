# DYOM 0.9.7 — walka aktorów

[Plan źródłowy](DYOM-0.9.7-Combat-AI.pdf) · [Audyt 68 punktów planu](Combat-AI-0.9.7-audyt.md) · [Instrukcja po angielsku](../GUIDE.md#combat-ai)

## Jak włączyć i porównać tryby

W obu edytorach wejdź w **Settings → Combat**. Domyślny **Enhanced** stosuje profile broni i koordynuje atak. **Classic** przywraca dawny rytm, wybór najbliższego widocznego NPC i brak kolejki. Zachowuje zapisane style oraz limit na wypadek powrotu do Enhanced. Poprawki dotyczące widoczności i przesyłania aktualizacji obowiązują w obu trybach.

W **Melee attackers** wybierz **Auto (2-5)** lub stały limit 1–6. Każdy cel ma własną kolejkę. Auto dopuszcza dwóch napastników. Od sześciu chętnych dopuszcza trzech w grupie z bronią białą lub mieszanej. Gdy cała kolejka walczy gołymi rękami, 6–11 chętnych dostaje cztery miejsca, a od 12 chętnych jest pięć miejsc. Na jeden cel przypada najwyżej jedna piła.

Grupy bez broni od sześciu osób zajmują sektory 2,5–4 m od celu i korygują położenie co 1,6–3,4 s. Przy ustępowaniu miejsca aktor może zrobić krok w bok lub w tył, pozostając zwrócony do celu. Dla pozostałych grup dystans oczekiwania wynosi 4–6 m. Ograniczenia posterunku i zasięgu wykrywania pozostają w mocy. Pobliskie postacie dostają pierwszeństwo po dwóch potwierdzonych trafieniach, po 3 s od pierwszego zamachu lub po jednym ataku piłą. Jeden zamach może dać najwyżej jedno potwierdzenie. W Enhanced przypadkowy cios NPC w członka własnej grupy nie zadaje obrażeń. Dotyczy to również pary Friend i Follow.

W panelu **Actors → Combat settings → Combat style** lub w klasycznym **Edit Actor** wybierz styl niezależnie od zadania. Ustawienie **Behaviour → Legacy** dotyczy konkretnego aktora. Importowane pliki DYOM 8.1 otrzymują wartości domyślne w pamięci. Plik źródłowy pozostaje bez zmian.

| Styl | Pamięć | Odległość do celu przy wyjściu z posterunku | Zachowanie |
| --- | ---: | ---: | --- |
| Balanced | 3 s | 12 m | Podstawowe tempo i osłony |
| Aggressive | 6 s | 15 m | Częstsze szarże, krótsze przerwy |
| Defensive | 4,5 s | 8 m | Więcej osłon, bez szarż, jedna próba gardy przy walce pięściami |
| Supportive | 5 s | 10 m | Więcej osłon, Ally Hold w walce osłania gracza jak Ally Follow |

W Enhanced aktor Legacy walczący od początku pięściami lub bronią białą ściga widoczny cel w zasięgu wykrywania. Może oddalić się od startu o ponad 8 m, również w misjach z importu. Strażnik przy granicy posterunku zwalnia, może dokończyć cios w miejscu i ruszyć za celem w stronę środka.

Przy pościgu pieszym z bronią białą lub pięściami próg sprintu wynosi 4 m dla Aggressive, 7 m dla Balanced, 9 m dla Supportive i 12 m dla Defensive. Przy większym dystansie aktor sprintuje, jeśli rola i granica posterunku na to pozwalają. Aggressive podchodzi bliżej i korzysta z krótszych czasów profilu broni, Defensive zostawia więcej miejsca i korzysta z dłuższych. Zamach piły trwa odpowiednio 600 i 800 ms przy kroku symulacji 200 ms.

Odległość do celu nie powiększa posterunku. Strażnik pozostaje w obrębie 6 m, a aktor Legacy po utracie amunicji ma ograniczenie 8 m od kotwicy. Defensywny lub wspierający aktor taktyczny z mniej niż 30% zdrowia po śmierci co najmniej połowy grupy szuka osłony w obrębie promienia ataku. Po 6 s bez zagrożenia wraca do zadania. Morale jest wyłączone dla zachowania Legacy i misji z importu.

## Mechanika i ograniczenia

- Pętla hosta co 200 ms sprawdza aktualny cel, wybiera napastników i zatwierdza sterowanie. Od 20, 40 i 80 walczących postaci pełne przeszukiwanie możliwych celów NPC przypada odpowiednio na co drugi, trzeci lub czwarty tick. Utrata widoczności kończy celowanie w tym samym ticku. Widoczny cel NPC pozostaje wybrany przez minimum 2 s, później konkurent potrzebuje przewagi 30% po uwzględnieniu trafień i liczby strzelców.
- Pierwszy cios wymaga wejścia w zasięg 2,3 m. Kolejne zależą od broni. Termin jest losowany na siatce 200 ms, żeby zaokrąglenie do kolejnego ticku mieściło się w granicach profilu. Opóźnienia klienta mogą wydłużyć rzeczywisty czas. Policja zachowuje osobny interwał 1700 ms.
- Piła podczas zapowiedzi pozostaje wyłączona, podczas ataku pozwala tylko na chód i skręt do 18° na tick. Trafienie oznacza krótszy odpoczynek. Filtr dopuszcza jedno zdarzenie obrażeń na parę napastnik–ofiara co 250 ms, także dla piły gracza. Fazy dotyczą NPC.
- Snajper trzyma pozycję i korzysta z promienia ataku. Po wejściu w zasięg ognia strzelec może oddać pierwszy strzał bez dalszego podejścia. Między seriami może zmniejszać dystans lub zejść w bok. Po trafieniu przez cel lub gdy gracz strzela w jego kierunku, aktor wstrzymuje dobrowolne podejście na 1,2 s. Zablokowany strzał zatrzymuje serię. Po 1,5 s aktor szuka miejsca z boku. Poszukiwania osłon mają wspólny limit jednego na 200 ms.
- Silnik GTA może dokończyć animację po zwolnieniu przycisku. Próba gardy zależy od silnika i nie zapewnia odporności. Aktorzy poza streamingiem nie mają aktywnego AI. Serwer zamraża odległych aktorów powyżej 140 m od hosta. Wyjście hosta kończy sesję.

## Zasięg i obrażenia po kolejnych próbach w Legacy

| Broń | Preferowany dystans | Zasięg otwarcia ognia AI |
| --- | --- | --- |
| Shotgun | 7–10 m | 22 m |
| Sawed-Off | 4–7 m | 16 m |
| Combat Shotgun | 8–12 m | 25 m |
| Pistolety | 10–16 m | 30 m |
| SMG | 10–18 m | 35 m |
| AK-47 i M4 | 15–25 m | 45 m |

Aggressive dąży do dolnej granicy, Balanced do środka przedziału, Defensive do górnej. Nadal obowiązują widoczność, wybór celu, bezpieczna linia strzału, rola i ograniczenia ruchu. Zasięg dotyczy decyzji AI. Faktyczne trafienie zależy także od broni i silnika GTA. W próbie „Kill Sweet” sprawdź pierwszy strzał po wejściu z większej odległości w zasięg strzelby. Dla dwóch SMG po drugiej stronie ulicy sprawdź ostrzał i wznowienie serii po kroku w bok.

W „Attack the Terrorist Base Ocean” około 18,9 s gracz ma około połowy paska zdrowia. Przy wejściu w bramę kilka postaci prowadzi ogień, a około 19,6 s zaczyna się ekran niepowodzenia. Z samego obrazu nie da się ustalić liczby przyjętych trafień ani zastosowanego mnożnika.

Wartości dla obrażeń NPC przeciw graczowi wynoszą 0,25 dla importu Legacy i 0,5 dla edytora, także przy ustawieniu zachowania aktora Legacy. Każde trafienie rozlicza się osobno, najpierw z pancerza. Przy 4 punktach pancerza dwa trafienia po 20 w Legacy zabierają łącznie 6 HP. Jeśli po przeliczeniu pozostałoby najwyżej 0,5 HP, zdarzenie kończy silnik gry.

Host może włączyć `/dyomcombatdebug`. Nagłówek pokazuje liczbę zdarzeń trafień i zablokowanych ciosów sojuszniczych. Pole `raw` oznacza zgłoszoną wartość przed przeliczeniem. Osobny wiersz podaje ostatnie przeliczenie obrażeń hosta, broń, pancerz i część przypadającą na HP. Wiersz `Death` zachowuje ostatniego zabitego NPC i sprawcę zgłoszonego przez silnik. Przy aktywnej diagnostyce wpisy o przeliczeniach i śmierci NPC trafiają również do lokalnego dziennika debugowania z czasem w ms.

## Ponowna kontrola zaleceń z nagrań Legacy

Punktem wyjścia był commit `de189f8`. Tabela opisuje wyniki testów Lua. Serwer i klient w tych testach korzystają z symulowanych zdarzeń MTA.

| Scena i zalecenie | Sprawdzone zachowanie | Testy w katalogu `tests` |
| --- | --- | --- |
| Dach, ciosy w sojuszników | W Enhanced cios nie odejmuje HP aktorowi z tej samej grupy, także gdy jest chroniony. Rywale nadal otrzymują obrażenia. | `combat_debug.lua` |
| Dach, liczba napastników | Grupy 6–11 osób mają cztery miejsca, od 12 osób pięć. Sprawdzono granice 5/6 oraz 11/12, grupę mieszaną, limit ręczny i piłę. | `combat_melee.lua`, `combat_groups.lua`, `combat_legacy.lua` |
| Dach, ruch oczekujących | Oddzielne sektory, zmienny promień 2,5–4 m i krok w tył przodem do celu. Po utracie celu sterowanie wraca do stanu spoczynku. | `combat_melee.lua` |
| Dach, rotacja | Dwa zdarzenia w jednym zamachu liczą się jako jedno trafienie. Pudła oddają miejsce po upływie limitu. | `combat_melee.lua` |
| Kill Sweet, dystans | Sprawdzono pierwszy strzał przy wejściu w zasięg wszystkich 11 ID z tabeli, cztery style, posterunek i podejście między strzałami. | `combat_weapons.lua` |
| Odpowiedź na serię | Poprawiono reakcję po zmianie celu drugiego strzału po 100 ms. Ograniczenie 400 ms dotyczy tylko nasłuchiwania w okolicy. Aktor przerywa podejście, odpowiada ogniem i wznawia ruch. | `combat_review.lua` |
| Strzelcy po drugiej stronie ulicy | Sprawdzono serię, ruch boczny w przerwie, wznowienie ognia, zmianę osłony i wstrzymanie strzału za sojusznikiem. | `combat_weapons.lua`, `combat_groups.lua` |
| Brama, obrażenia od kilku aktorów | Sprawdzono mnożnik przypisany przez serwer, pancerz, zdrowie, ciosy, strzały, śmiertelne trafienie i odrębne ustawienie edytora. | `combat_legacy.lua`, `combat_debug.lua` |
| Ochrona gracza | Poprawiono ręczne odejmowanie HP i pancerza podczas przerywnika, swobodnej kamery, obezwładnienia i oczekiwania na ponowienie. Po restarcie obrażenia wracają. | `combat_legacy.lua` |
| Diagnostyka | Sprawdzono źródło śmierci NPC, blokady, broń, przeliczenie obrażeń oraz wyłączenie logowania. | `combat_debug.lua` |

## Wcześniejszy audyt zaleceń po nagraniach

Punktem odniesienia był commit `2bde567` na branchu `0.9.7`. W sześciu dodatkowych próbach ten kod nie spełniał zaleceń. Po poprawkach wszystkie sześć przypadków przeszło w `tests/combat_melee.lua`. Cały skrypt przeszedł też dla 50 różnych wartości początkowych generatora losowego.

| Zalecenie | Wynik kontroli w Enhanced | Próba |
| --- | --- | --- |
| Pościg Legacy poza 8 m | Potwierdzono ponowny atak po odejściu gracza, z zachowaniem limitu po wyczerpaniu amunicji. | Kij, łopata i piła w trzech stylach, wariant edytora i importu |
| Ograniczenia GUARD | Poprawiono podejście wzdłuż granicy. Punkt na trasie pomaga w ruchu, zasięg uderzenia nadal zależy od pozycji przeciwnika. | `moving along the post` |
| Powrót gracza do wnętrza posterunku | Poprawiono reakcję strażnika Defensive, gdy cel przeszedł na przeciwną stronę posterunku. | `crossing the post` |
| Obracanie przy krawędzi i przerywanie ciosu | Potwierdzono cios z miejsca, bez cyklu powrotów. Poprawiono zachowanie miejsca w kolejce podczas krótkiego wyjścia poza zasięg po długim podejściu. | `contested swing after a long approach`, wypchnięcie strażnika za linię powrotu |
| Skoki przy pozornym utknięciu | Potwierdzono brak skoków w nieruchomym tłumie i przy korektach pozycji. Pozostawiono celową próbę gardy Defensive przy walce pięściami. | `combat_melee.lua`, `combat_review.lua`, `friendly_ai.lua` |
| Style i rytm piły | Poprawiono wspólny start. Piła Aggressive zachowuje 600 ms przygotowania przy towarzyszu Defensive. | `mixed styles`, `combat_weapons.lua` |
| Wznowienie ataku po powaleniu | NPC oddaje miejsce i wyłącza atak podczas upadku i wstawania. Po odzyskaniu miejsca piła ponownie wymaga przygotowania. | `knockdown and recovery`, `combat_debug.lua` |
| Otaczanie celu | Poprawiono wybór miejsc dla oczekujących przy małym promieniu ataku i różnicy wysokości. | `short detection radius` |
| Płynna zmiana napastników | Potwierdzono zachowanie limitu, osobną kolejkę dla każdego celu i dopuszczenie kolejnych napastników. | `combat_groups.lua`, `combat_melee.lua` |
| Walka grupowa DYOM Legacy | W symulacji grup 1, 3, 5, 6, 9, 11, 12 i 15 NPC każdy dostał co najmniej jedno polecenie ataku. Konwerter przekazał dziewięciu przeciwników do pętli AI. | `combat_melee.lua`, `combat_legacy.lua` |

W kliencie MTA przy włączonym `/dyomcombatdebug` podczas upadku i wstawania sprawdź stan `down`. Po odzyskaniu kontroli przez NPC sprawdź, czy kolejny atak piłą poprzedza `windup`. W symulacji stan zadania GTA podaje test. Animacje, kolizje i utrata zdrowia wymagają osobnej próby w grze.

## Weryfikacja

W katalogu głównym repozytorium wykonaj poniższe polecenia. Do trzech testów oryginalnych misji ustaw zmienną `DYOM_SAMPLES` na katalog zawierający `DYOM1.dat`, `DYOM2.dat`, `DYOM3.dat` i `DYOM5.dat`.

```sh
set -e
for test in tests/*.lua; do lua5.1 "$test"; done
texlua tests/lua51_limits.lua
lua5.1 tests/combat_benchmark.lua
```

W środowisku testowym uruchomiono cały zestaw także przez `texlua`. Spośród 108 skryptów 105 przeszło, trzy pominęły próby z powodu braku powyższych plików. Były to `legacy_import.lua`, `legacy_leave_route.lua` i `legacy_passengers.lua`. Test `combat_legacy.lua` przekazuje ustawienia dziewięciu przeciwników z konwertera DYOM do pętli walki. Wykorzystuje syntetyczne rekordy odpowiadające sytuacji na dachu. Oryginalny plik misji #30178 nie był dostępny. Sprawdzono składnię Lua 5.1, limity 143 skryptów z manifestu, pięć manifestów XML i jeden plik JSON.

Na lokalnie zbudowanym serwerze Linux MTA 1.7-custom x64 zasób `dyom_mta` uzyskał stan RUNNING. Polecenie `restart dyom_mta` zakończyło się pomyślnie, dziennik skryptów pozostał pusty. W konfiguracji testowej pozostawiono domyślne uprawnienia ACL i interwał synchronizacji 400 ms.

| Scenariusz automatyczny | Skrypt w katalogu tests |
| --- | --- |
| 20 prób na broń, zasięg otwarcia ognia, odpowiedź na ostrzał, ruch boczny, brak amunicji, uniknięcie piły, odporność na powtórne naliczenie obrażeń | combat_weapons.lua |
| 10 na 10, trzy frakcje i neutralny NPC, pięć pił i dwóch graczy, powrót do zadań, osłony i morale | combat_groups.lua |
| Rozsunięcie pierwszych ciosów, utrata widoczności, walka zza osłony, granice alarmu i wznowienie zadań | combat_review.lua |
| Pościg NPC uzbrojonego w łopatę, kij lub piłę, zmiana napastników, granice posterunku oraz grupy 1, 3, 5, 6, 9, 11, 12 i 15 NPC | combat_melee.lua |
| Flagi aktorów importowanych z DYOM 8.1 i profile ich broni | combat_legacy.lua |
| Tryby misji, styl aktora, zapis i przekazanie ustawień do gry | combat_settings.lua, editor_actor_panel.lua, classic_menu.lua, actor_pickup.lua |
| 30 aktorów i czterech graczy, wyjście gościa, pojedyncze naliczenie trafienia, kolejność pakietów | host_sync.lua, coop_runtime.lua, combat_packets.lua |
| Dostęp hosta do nakładki i prezentacja pomiarów | combat_debug.lua |

W symulacji z prostym modelem ruchu na płaskim terenie przed poprawką (`f877599`) aktor przerywał pościg przy dawnej granicy, a grupa z importu traciła wszystkie miejsca do ataku. Po poprawce dziewięciu przeciwników utrzymało cztery miejsca po oddaleniu się gracza i każdy wykonał co najmniej jedno polecenie ataku. Test mierzy sterowanie NPC. Skuteczność trafień i przebieg animacji wymagają klienta GTA.

## Pomiar pętli Lua

Bazą jest `f609f55` z main. Użyto tych samych plików `tests/combat_benchmark.lua` i `tests/support/combat_world.lua` w obu wersjach. Dwie grupy Assault z M4 w kwadracie 32 × 32 m, przeszkoda pośrodku, gracz poza zasięgiem. Każdy przebieg miał 10 ticków rozgrzewki i 100 pomiarowych. Podano medianę p95 z pięciu przebiegów Lua 5.1 oraz średnią liczbę wywołań `isLineOfSightClear` na tick. [Surowe wyniki](combat-benchmark.csv).

| NPC | main p95 | Enhanced p95 | main LOS | Enhanced LOS |
| ---: | ---: | ---: | ---: | ---: |
| 20 | 0,806 ms | 0,899 ms | 97,1 | 42,2 |
| 50 | 3,283 ms | 2,315 ms | 308,9 | 95,6 |
| 100 | 9,173 ms | 4,606 ms | 677,4 | 189,7 |

Porównanie można powtórzyć z katalogu głównego repozytorium poleceniem `python3 tests/compare_combat.py > wyniki.csv`. Skrypt pobiera pliki wersji bazowej z lokalnej historii Git. Wymaga programu `lua5.1` w PATH lub bezwzględnej ścieżki do niego w zmiennej `LUA`.

Przy 20 NPC czas wzrósł o 0,093 ms. Przy 50 i 100 NPC spadł. Pomiar obejmuje kod Lua z symulacją funkcji silnika. Test nie mierzy czasu renderowania, kosztu kolizji w GTA ani rzeczywistej przepustowości sieci. W tym scenariuszu nie było zgłoszeń o widoczności graczy.

## Próby wymagające klienta MTA

1. Włącz `/dyomcombatdebug`. Ustaw aktora Legacy z łopatą w Aggressive około 9 m od gracza, z promieniem ataku co najmniej 15 m. Poczekaj na cios przy krawężniku, odejdź i sprawdź wznowienie pościgu bez naprzemiennych obrotów i skoków. Powtórz z kijem oraz piłą w trzech stylach. Dla GUARD sprawdź ponowne wejście gracza na posterunek.
2. W misji Legacy z dziewięcioma nieuzbrojonymi przeciwnikami oddal się po pierwszym kontakcie, zachowując widoczność i zasięg wykrywania. Przy Auto powinny pozostać cztery miejsca do ataku, jeżeli co najmniej sześciu przeciwników może dosięgnąć celu.
3. Na docelowym kliencie 1.6 uruchom tę samą misję w Enhanced i Classic. Sprawdź cios przy ścianie i na schodach, zejście z toru piły, serię za sojusznikiem oraz strzał snajpera z 55 m przy promieniu 60 m.
4. Po zerwaniu kontaktu wzrokowego przejdź za inną przeszkodę. Patrol powinien wrócić na trasę, strażnik na posterunek, a eskorta do gracza. Sprawdź kontynuację celów i sekwencji.
5. Dla 20, 50 i 100 NPC użyj u hosta `/dyomcombatdebug`. Nagłówek co 2 s podaje p95 czasu klatki i AI, liczbę sprawdzeń linii widzenia na tick oraz całkowity ruch klienta w KiB/s. Nad aktorem widać stan, cel, czas, miejsca i licznik przyjętych zdarzeń piły względem zgłoszonych. Porównaj kilka okien przy tej samej kamerze.
6. W Co-op porównaj te same próby z udziałem gości. Przy 30 NPC i czterech graczach sprawdź właściciela przez `/dyomsyncdebug`, także po rozłączeniu gościa. Oceń rzeczywiste obrażenia, animacje i opóźnienie. Te próby oraz końcowy balans wymagają gry z klientami.
