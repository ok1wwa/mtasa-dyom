DYOM MTA 0.9.8 – Pojazdy w DYOM Legacy i poprawki misji
Samodzielny tryb gry dla MTA: San Andreas 1.6.0, build 22864 lub nowszy.

Zmiany w 0.9.8
- W Legacy cel Telecar tworzy własny pojazd. Gospodarz zajmuje miejsce
  zapisane w polu ammo pliku DAT. 0 oznacza kierowcę, 1 i kolejne numery
  oznaczają pasażerów. Kierowca NPC może prowadzić już od pierwszego celu.
- Aby umieścić gracza w aucie, które już istnieje, użyj akcji gracza
  Enter car (-4) lub Sit in car (-6). Pierwsza prowadzi gracza do drzwi,
  druga od razu umieszcza go na siedzeniu. Jeśli kolejny cel jest ujęciem
  kamery, akcja rozpoczyna się wraz z nim. Leave car (-5) wysadza gospodarza.
  Goście zachowują własne miejsca, jeśli pojazd i fotel są nadal dostępne.
- Wyszukiwanie obejmuje auta w tym samym wnętrzu i wymiarze, bliżej niż
  999 m od postaci. Dla aut ustawionych na mapie liczy się pozycja z DAT,
  dla aktywnego auta misji jego aktualne położenie. Gra uwzględnia miejsca
  zarezerwowane dla NPC. Gdy wybrany fotel jest zajęty lub go nie ma,
  może użyć innego wolnego miejsca pasażera w tym samym aucie. Jeśli przez
  2,5 s nie uda się posadzić gracza, misja kończy się z komunikatem.
- Po Telecar lub wejściu do samochodu misji gospodarz musi pokonać powiązane
  markery właśnie tym autem. Może siedzieć obok kierowcy NPC. Gdy wysiądzie,
  gra przypomni mu o powrocie. Zniszczenie wymaganego auta oznacza porażkę.
- Wznowienie przywraca postęp nagrania Carrec, przydział kierowcy,
  trasę pieszego i ustawienia pościgu. Łapówka zachowuje limit gwiazdek.
- Po ponownym dołączeniu wracają informacje o zadaniach równoległych,
  obiektach, wyścigu i przedmiotach. Zakończona trasa nie blokuje sterowania.
  Gra zalicza też szybkie przejazdy przez metę między odczytami pozycji.
- Import DAT pomija rezerwacje miejsc niewidocznych aktorów. Kolejni
  kierowcy tego samego samochodu zachowują własne trasy i pościgi.
  Przy chwilowym błędzie gra ponawia próbę posadzenia NPC co 250 ms
  przez sekundę. Pasażer z akcją Leave car nie przejmuje kierownicy.
- Po powrocie do misji gracz zachowuje zaliczony punkt, zebrane przedmioty
  i czas ich odnowienia. Jeśli drużyna wykonała zbiórkę pod jego nieobecność,
  po zniknięciu przedmiotu gra zalicza wymaganie bez przyznawania nagrody.
  Powrót w trakcie przerywnika przywraca bieżące ujęcie, napisy i dźwięk.
- Edytor zachowuje połączenia przyczep i wagonów kopiowanych razem z pojazdem
  ciągnącym. Sprawdza też nakładające się grupy przedmiotów do zebrania.
- Kolejność na mecie zależy od chwili przekroczenia linii między odczytami.
  Postój na mecie nie zalicza kolejnych okrążeń. Gra uwzględnia nachylenie
  trasy i odstępy między bramkami, także na zakrętach. Opóźnione wczytanie
  kierowcy nie zatrzymuje nagrania Carrec pozostałym graczom.
- Serwer sprawdza rozmiar gotowego mission.json przed zapisem i kopiowaniem.
  Jeśli plik przekracza 1 MiB, skróć nagrania lub zmniejsz misję. Poprzedni
  zapis pozostaje dostępny. Zasoby w osobnych plikach mają własne limity.
- Pełną listę poprawek i zakres testów znajdziesz w CHANGELOG.md.

Zmiany w 0.9.7
- W obu edytorach wybierz Settings → Combat → Enhanced lub Classic.
  Enhanced jest domyślny. Classic wyłącza nowe taktyki bez kasowania ustawień.
- Melee attackers pozwala wybrać od 1 do 6 napastników na cel. Auto daje
  dwa miejsca. Od sześciu napastników daje trzy miejsca w grupach z bronią
  lub cztery w grupach bez broni. Od dwunastu nieuzbrojonych daje pięć.
  Tylko jedno miejsce może zająć piła. Gdy inni czekają w pobliżu, zmiana
  następuje po dwóch trafieniach, 3 s od pierwszego zamachu lub ataku piłą.
- W importowanych misjach Legacy wrogowie i cele do zabicia zachowują 60%
  pierwotnej celności, pozostali aktorzy 80%. Aktorzy zadają graczom 25%
  bazowych obrażeń. W misjach z edytora mnożnik pozostaje na poziomie 50%.
- Domyślny promień ataku aktora wynosi 10 m. W Enhanced zasięg ostrzału
  zależy od broni, a snajperzy korzystają z promienia ataku.
- W Enhanced przeciwnicy Legacy walczący od początku wręcz mogą ścigać
  gracza dalej niż 8 m od startu. Dotyczy to również importowanych misji.
  Ograniczenie 8 m pozostaje dla strzelców Legacy po wyczerpaniu amunicji.
- Actors → Combat settings → Combat style pozwala wybrać styl walki niezależnie
  od zadania aktora. Dostępne są Balanced, Aggressive, Defensive i Supportive.
- Host może włączyć i wyłączyć diagnostykę poleceniem /dyomcombatdebug.
  Wyniki testów i opis ustawień znajdziesz w docs/Combat-AI-0.9.7.md.

Zmiany w 0.9.6
- Dodano śnieżne tekstury mapy w Legacy i edytorze oraz przeloty samolotów
  w misjach z ruchem ulicznym. Drużyna widzi ten sam wariant mapy i loty.
- Edytor uruchamia się na Grove Street. W zakładce Player broń główna
  ma teraz nazwę Main weapon. Strzałki przy wejściach lekko falują.
- Naprawiono przejścia przy włączonym Compact HUD, synchronizację aktorów
  i pojazdów w kooperacji oraz wykrywanie gracza przez przeciwników.
- Usunięto przełączniki animacji i kierunku lotu. Obie funkcje działają
  automatycznie. W narzędziach kamery użyj Freecam, a przerywniki dodawaj
  w Objectives. Pełny wykaz zmian znajdziesz w CHANGELOG.md.

Aktualizacja serwera
- Na GitHubie wybierz gałąź main, a następnie Code → Download ZIP.
  Zrób kopię missions/, legacy/, index.json i plików mission_library_v2.json*.
  Zachowaj też własne ustawienia gamemode/config.lua, jeśli masz taki plik.
- Wyłącz konkurujące tryby gry oraz skrypty logowania, spawnu i kamery,
  w tym domyślny zasób play. Rozpakuj paczkę do katalogu dyom_mta z nowym
  meta.xml w jego głównym folderze. Przywróć własne ustawienia serwera.
- W konsoli serwera wpisz refresh, a następnie restart dyom_mta.
  Aby włączyć formularz rejestracji, po refresh wpisz w konsoli serwera
  aclrequest allow dyom_mta function.addAccount
  Jeśli katalog zasobu ma inną nazwę, użyj jej zamiast dyom_mta.
  Szczegółową instrukcję instalacji znajdziesz w GUIDE.md (Install or update a server).

Logowanie i rozgrywka
- Każdy serwer korzysta z własnych kont MTA i własnej biblioteki misji.
  Znajomym na innych serwerach możesz przekazać misję w paczce ZIP.
- Po pobraniu plików zobaczysz formularz logowania na tle 14 panoram
  San Andreas. Kamera automatycznie zmienia ujęcia.
  Tab przełącza pola, Enter zatwierdza formularz. Panel może zapamiętać
  nazwę konta. Hasła nie zapisuje na dysku. Aktywne logowanie MTA pozostaje
  ważne po restarcie gamemode’u.
- Graj w misje otwiera bibliotekę, Moje misje filtruje ją według autora,
  a DYOM Legacy otwiera listę klasycznych misji .dat.
- Edytor misji możesz też otworzyć i zamknąć przez F7 lub /dyom.
- Edytor ma prywatny wymiar, który pozostaje zarezerwowany podczas testu F3.
  Po misji uruchomionej z edytora wracasz do niego. Po grze z głównego
  menu wracasz do menu. Ponowienie misji pozostawia graczy w rozgrywce.
- Po rozłączeniu gość ma 10 minut na powrót z tego samego urządzenia
  i konta. Użyj przycisku Wróć w menu albo /dyomrejoin.
- Wylogowanie jest dostępne w menu głównym. Żeby przełączyć konto,
  najpierw zakończ grę i zamknij edytor.
- Czat pozostaje ukryty aż do wejścia do edytora lub misji. Menu i edytor
  odtwarzają dźwięki kliknięcia i najechania kursorem na przyciski.
- W trzech panoramach nad dachami San Fierro i Los Santos kamera
  pokazuje miasto bez chmur, a mgła zaczyna się dalej za budynkami.

Menu główne, kooperacja i powtórki
- Menu ma ciemne tło i kremowe napisy. Złoty pasek ze strzałką
  wskazuje opcję pod kursorem. Kliknij, aby ją otworzyć.
- Listy misji, kooperacja, powtórki, ustawienia oraz ekrany logowania
  i rejestracji korzystają z tego samego stylu.
- W zakładkach Graj w misje i Moje misje wyszukasz misje po nazwie
  lub autorze. Strony zmienisz strzałkami. Wybierz wiersz i kliknij
  akcję. Usunięcie misji wymaga potwierdzenia.
- W DYOM Legacy gracze i aktorzy ze skinem 0 (CJ) dostają losową górę,
  spodnie i buty przy każdym nowym podejściu. Po powrocie do sesji lub
  wznowieniu od punktu kontrolnego zachowują swój strój.
- Tryb śniegu znajdziesz w DYOM Legacy, w /dyomlegacy oraz w lobby
  kooperacji Legacy. Wybór gospodarza obowiązuje całą drużynę, również
  w losowych misjach online. Po wyjściu z sesji gość odzyskuje własne
  ustawienie. Wylogowanie wyłącza tryb śniegu.
- W edytorze otwórz Settings → World → Snow mode (w Classic wybierz Settings
  → Snow Mode). Wybór zapisuje się w misji i jest niezależny od ustawień
  DYOM Legacy. Śnieg nie zmienia pogody ani przyczepności pojazdów.
- W DYOM Legacy wybierz partnera. Jeśli nie zaznaczysz misji, zaprosisz
  go do losowej misji online. Grę rozpoczniesz w zakładce Kooperacja.
- Po kliknięciu Losuj online w DYOM Legacy zobaczysz status pobierania
  i numer próby. Przycisk pozostaje nieaktywny do końca ładowania.
  W razie błędu komunikat pojawi się nad przyciskami. Gracze w lobby
  kooperacji także widzą, że trwa ładowanie losowej misji.
- Kooperacja (Co-op) otwiera osobne lobby z menu głównego. Gospodarz
  i goście widzą listę graczy oraz statusy zaproszeń.
- Powtórki (Replays) otwierają się w menu głównym. Możesz włączyć nagrywanie
  misji, zmienić dźwięk powtórek i przeglądać nagrania po cztery na stronie.
  Wybierz nagranie i kliknij Odtwórz. Backspace wraca do listy, F1 do menu
  głównego. Usuwanie nagrania wymaga drugiego kliknięcia.
- Pod przyciskami w menu jest półprzezroczyste tło. Pod przyciskiem
  Wyloguj się znajdziesz numer wersji uruchomionej na serwerze.

Ustawienia i skróty
- Ustawienia w menu głównym zapisują preferencje na Twoim komputerze.
  Rozmiar tekstu (Text size) zmienisz od 80% do 140% z podglądem na żywo.
  Pole widzenia (FOV) zmienia kąt widzenia pieszo i w pojazdach (70–120°).
  Przesuń suwak w prawo, żeby zobaczyć więcej otoczenia. Przerywniki zachowują własne kadry.
  Kompaktowy HUD (Compact HUD) zmniejsza interfejs GTA i przesuwa okrągły radar
  bliżej lewej krawędzi. Zawiera cyfry zegara i ikonę pięści w HD.
  Domyślnie jest wyłączony i może obniżyć liczbę klatek na sekundę.
  Ten sam suwak FOV znajdziesz też w F2 → Kamera. Nowe ujęcia Freecam
  wykorzystują wybrany kąt, a zapisane kadry zachowują własne ustawienia.
  Styl menu (Menu style) przełącza edytor między Modern i Classic.
- W menu głównym wybierz Ustawienia → Dźwięki. Każdy efekt ma własny suwak
  głośności (0–100%, domyślnie 50%) i przełącznik wyciszenia. Możesz osobno
  ustawić dźwięki najechania kursorem, kliknięcia, punktu wznowienia, otwarcia
  edytora, zapisu i ukończenia misji. Wyciszenie zachowuje poziom głośności.
  Ustawienia nie wpływają na muzykę ani dźwięki dodane przez autora misji.
- W Ustawieniach menu głównego zmienisz skróty powrotu do menu (F1),
  narzędzi twórcy (F2), testowania misji (F3), wyjścia z misji (F4)
  i menu edytora (U). Kliknij skrót i naciśnij wolny klawisz. Esc anuluje
  wybór. Gra zapisuje zmiany lokalnie.
- Przycisk Play mission zachowuje tę samą nazwę po zmianie skrótu.

Tworzenie misji
- Add objective ma oddzielne sekcje Original i Optional. W Optional → Events
  znajdziesz Key input. Press key wymaga naciśnięcia wybranego klawisza.
  Type letters wymaga wpisania w grze 1–16 liter A–Z bez otwierania czatu.
  Wielkość liter nie ma znaczenia. Pomyłka zeruje postęp. Wyłącz Show letters
  on HUD, jeśli wskazówkę chcesz umieścić w treści celu. Możesz ustawić
  limit czasu. W Co-op wystarczy poprawna odpowiedź jednego gracza.
- W Optional: Player znajdziesz cel Pager. Z rozwijanej listy wybierz
  jeden z trzech wyglądów urządzenia. Wpisz wiadomość i ustaw czas pokazu.
- W Optional: Actors znajdziesz cel Photograph dead actor. W kooperacji
  zdjęcie może zrobić dowolny członek drużyny.
- Zmiany pogody, godziny i minut od razu widać w edytorze.
  Po teście misji wraca podgląd, a po zamknięciu edytora gra przywraca
  wcześniejszą pogodę, czas i tempo zegara.
- W Pick-ups → General zmienisz skalę przedmiotu od 0,1 do 5 z podglądem
  na żywo. Ustawienie działa w misjach solo i w kooperacji.
- W Pick-ups umieść np. teczkę (Briefcase) lub kartę dostępu (Keycard).
  W Actors → General → Drop pick-up on death wybierz jej numer. W menu
  klasycznym znajdziesz tę opcję w Edit Actor. Przedmiot pojawi się
  w miejscu śmierci aktora. Każdy pick-up możesz przypisać jednemu aktorowi.
  W celu Collect pick-ups wybierz ten sam numer. Jeśli gracz ma najpierw
  zrobić zdjęcie, ustaw pojawienie się przedmiotu na cel następujący
  po Photograph dead actor. Przy ustawieniu 0 przedmiot wypadnie od razu.
- Show picture i podgląd w edytorze odtwarzają animowane GIF-y z plików
  misji oraz linków internetowych.
- W obu edytorach możesz dobrać ubrania CJ-a dla aktorów ze skórką 0.
  Wybrany strój widać także podczas rozgrywki.
- Gracz i aktorzy mogą używać różnych modeli broni o tym samym ID.
- Poradniki w katalogach actors, vehicles i weapons zawierają listy ID i nazw.
  Zapis misji zachowuje własne zmiany w poradnikach.
- Copy i Duplicate zachowują animację widoczną w panelu aktora nawet
  przed kliknięciem Apply changes. Oryginał nadal możesz edytować.
  Animację widać też podczas przenoszenia kopii i po powrocie w jej zasięg.
- Przyciemnienie obrazu podczas ładowania i na początku cutscenki
  nie zmienia głośności dźwięków GTA.
- Jeśli nie słychać kroków lub silników, wpisz /dyomsfx i chodź lub jedź
  przez 5 sekund. Wynik pokazuje dostępność archiwów GTA oraz liczbę zdarzeń
  dźwiękowych, bez pomiaru głośności. /dyomsfx reset przywraca domyślne
  filtry dźwięków świata i otoczenia w kliencie MTA i powtarza test.

Narzędzia twórcy
- F2 otwiera Narzędzia twórcy w edytorze i podczas testu własnego szkicu.
  Klawisz zmienisz w Settings. U nadal otwiera menu edytora. F3 zawiesza
  podgląd na czas testu. Po F4 wracają ustawienia edycji. Zwykła rozgrywka,
  Co-op i powtórki nie udostępniają narzędzi twórcy.
- Latanie i No clip korzystają z WASD, Space i lewego Ctrl. Lewy Shift
  przyspiesza, lewy Alt spowalnia. Pieszo, także z otwartym menu edytora lub panelem F2, naciśnij F11
  i kliknij punkt na mapie. Esc lub F11 anuluje wybór. Masz też teleport XYZ i powrót.
- Freecam i Jetpack są w F2. W Freecam użyj kółka do zmiany pola widzenia,
  LPM do teleportu, Enter do przechwycenia kadru, Backspace do anulowania.
  H w kamerze Developer Tools ukrywa lub pokazuje HUD, czat i podpowiedzi.
  Po wyjściu z kamery wraca poprzednia widoczność.
  F2 → Kamera pozwala zapisać kadr i wrócić do niego we Freecam.
  Osiem miejsc i osiem kadrów zapisuje się lokalnie dla danego konta i serwera.
- Podgląd świata obejmuje pogodę, czas, chmury, mgłę i ruch uliczny.
  Narzędzia gracza pozwalają m.in. zmienić skin, włączyć nieśmiertelność
  i przywołać jeden pojazd tymczasowy. Znika on przed testem i po wyjściu.
- Diagnostyka pokazuje identyfikatory, trasy, strefy i współrzędne.
  W teście możesz pominąć cel lub uruchomić test od bieżącego celu.
  Restart i Play from selected odtwarzają aktywne obiekty, modyfikacje aut,
  pogodę, porę dnia, ustawienia policji, przedmioty misji i wymagane zbiórki.
  Przy wyborze z grupy test przyjmuje pierwsze dostępne numery z listy.
  Pominięte zbiórki nie dodają zdrowia, broni ani pieniędzy. Test nie
  odtwarza wcześniejszych walk ani animacji.
- Otwórz F2 i przeciągnij okno za tytuł lewym przyciskiem myszy. Jeśli masz
  włączony panel diagnostyczny, możesz osobno przeciągnąć pasek z XYZ.
  Esc anuluje przesuwanie. Położenie zapisuje się lokalnie dla danego
  konta i serwera. Opcja F2 → Diagnostyka misji → Resetuj położenie paneli
  przywraca oba panele po lewej stronie.

Latanie i lądowanie
- Kiedy jesteś pieszo, R przełącza lot w edytorze i podczas testu szkicu.
  Skrót działa po ukryciu okna edytora oraz na obu stronach F2
  z przyciskiem „Latanie [R]”. Cele wymagające wpisania R mają pierwszeństwo.
- W trybie Fly postać automatycznie obraca się w kierunku lotu
  i podczas ruchu przyjmuje pozycję swobodnego spadania.
- W trybach Fly i No clip przytrzymaj W i skieruj kamerę w górę lub w dół,
  żeby zmienić wysokość lotu. S działa w przeciwnym kierunku. A i D
  przesuwają postać w poziomie. Spacja i lewy Ctrl zmieniają wysokość.
- F2 → Poruszanie → Prędkość lotu. Ustaw suwakiem od 1 do 100 m/s
  (domyślnie 18 m/s). Puść przycisk myszy, żeby zapisać ustawienie
  dla danego konta i serwera. Esc anuluje zmianę. Lewy Shift przyspiesza
  do maksymalnie 100 m/s, a lewy Alt spowalnia.
- Fly mode wyhamowuje opadanie nad ziemią i dachami. Po wyłączeniu
  Fly mode lub No clip w powietrzu postać też zwalnia tuż przed lądowaniem.
  Aktywny No clip nadal pozwala przenikać przez podłoże.
- Fly mode i No clip automatycznie chronią przed obrażeniami podczas lotu.
  Po wyłączeniu lotu w powietrzu ochrona przed upadkiem trwa do lądowania.
  Ręczne ustawienie God mode pozostaje bez zmian.

Konfiguracja
W gamemode/config.lua ustawisz język menu (auto, pl, en), pozycję startową
edytora, pierwszy wymiar, czas panoram oraz przenikania. Domyślnie panel
dopuszcza pięć prób w ciągu 30 sekund. Dla zamkniętej grupy ustaw
registration = false i utwórz konta w konsoli serwera. Opcjonalna muzyka
wymaga własnego pliku audio, wpisu <file> w meta.xml i ścieżki w polu music.
Po zmianach uruchom gamemode ponownie.

Własne modele broni i listy ID
- Zapisz misję. W actors/README.txt, vehicles/README.txt i weapons/README.txt
  znajdziesz odpowiednie ID i nazwy z MTA. Edytor uzupełni starsze,
  niezmienione instrukcje. Pliki z własnymi notatkami zostaną zachowane.
- Do weapons/ dodaj np. 24_Red.dff i 24_Red.txd oraz 24_Blue.dff i 24_Blue.txd.
  Pierwsza liczba to ID broni (24), a nie ID modelu GTA (348).
- Wybierz Mission files > Check mission files. W Actors > Combat settings
  wybierz wariant w polu Weapon i kliknij Apply changes. Drugiemu aktorowi
  możesz przypisać inny wariant tego samego ID. Zwykła pozycja przywraca
  wygląd GTA. W menu klasycznym otwórz listę Weapon spacją.
- W Player > Main weapon oraz Player > Select equipment ustawisz warianty
  startowe dla graczy. W Pick-ups > Contents > Weapon wybierzesz model
  przedmiotu na ziemi. Po podniesieniu zachowa on wygląd, również gdy
  upuścił go aktor. Aktorzy z losową bronią używają standardowych modeli.
  Eksport ZIP obejmuje wszystkie pary.

Zmiany w 0.9.4 – Mission Assets
- Po zapisie zajrzyj do katalogu misji na serwerze. W każdym podfolderze
  znajdziesz instrukcję README.txt. Edytor zachowuje własne zmiany w niej.
- Skopiuj parę detective.dff i detective.txd do actors/. W zakładce Actors
  lub Player otwórz wybór skina, kliknij Mission skins i Refresh.
  Losowanie skinów dla gości nadal korzysta tylko z postaci GTA.
- Do vehicles/ możesz dodać np. 411_Ferrari.dff i 411_Ferrari.txd.
  Wybierz Mission vehicles i Refresh. Liczba 411 oznacza bazowy model GTA.
  Bez prefiksu sprawdź lub wybierz bazę w katalogu. Zadbaj o zgodność
  typu pojazdu i liczby miejsc. Warsztat blokuje montaż części w takich
  pojazdach. Kolory, malowania, tablice i drzwi zależą od modelu.
- Dla czołgów użyj np. par 432_t34.dff i 432_t34.txd oraz 432_tiger.dff
  i 432_tiger.txd. Podczas gry oba korzystają z fizyki, kolizji i działa
  oryginalnego Rhino. Każdy widoczny model zajmuje dodatkowo jeden lokalny
  pojazd. Po eksplozji widać wrak Rhino. Modele powinny mieć taki sam punkt
  odniesienia i układ wieży jak Rhino, aby lufa pokrywała się z linią strzału.
  W wariancie 432_t34 gra ukrywa standardowe koła samochodowe. Koła jezdne
  powinny być częścią gąsienic w modelu. W podmienionych czołgach kierowca
  jest ukryty po zajęciu miejsca, żeby nie wystawał poza kadłub.
- Wstaw pliki PNG, JPG lub GIF (również animowane) do images/. W celu Show picture kliknij Files,
  wybierz zdjęcie i sprawdź je przyciskiem Preview picture. Linki nadal działają.
- Łączny limit dla modeli i obrazów wynosi 128 plików i 64 MiB na misję.
  Jeden DFF lub TXD może mieć do 12 MiB, a obraz do 4 MiB.
  Używaj plików z zaufanych źródeł. Kontrola nagłówka i sumy SHA-256
  nie gwarantuje poprawności modelu.
- Przed startem gry uczestnicy pobierają użyte pliki. Ekran pokazuje
  postęp i graczy, na których czekasz. Przy ponownym uruchomieniu gra
  korzysta z lokalnej pamięci podręcznej. Jeżeli choć jedna osoba nie może
  załadować modelu, cała grupa zobaczy w jego miejscu oryginalny model GTA.
  Pozostałe warianty tego samego pojazdu zachowają własny wygląd.
- Po /dyomrejoin gość wraca do gry po załadowaniu plików. Pozostali grają
  dalej. Pięć minut bez postępu przerywa próbę powrotu. Powtórka zaczyna
  się po pojawieniu się gracza w misji.
- Przy tworzeniu kopii lub eksportowaniu ZIP edytor sprawdza, czy pliki
  modeli i zdjęć nadal istnieją. Pustą instrukcję zastępuje w kopii domyślna
  treść. Plik w źródłowym folderze misji pozostaje bez zmian.

Zmiany w 0.9.3
- Ruch uliczny uwzględnia wysokość drogi, kierunek jazdy i ustawienie aut
  na skrzyżowaniach. Po kolizji samochód szuka pasa na właściwym poziomie.
- Po ponownym dołączeniu do gry gość zachowuje stan z punktu kontrolnego.
  Aktorzy wznawiają trasę od zapamiętanego punktu.
- Edytor zapisuje pięć ostatnich wersji roboczych i ostrzega przed utratą
  zmian. Polecenie /dyomdraft wyświetla kopie. Serwer chroni indeks misji.
- /dyomreplays sprawdza powtórki. Poprawiono przewijanie nagrań,
  przerywanie scen i wczytywanie zmienionych plików Legacy.
Pełna lista zmian znajduje się w CHANGELOG.md.

Edytor ma jeden ciemny motyw z niebieskim oznaczeniem aktywnej zakładki.
Zakładki wybierasz z paska po lewej. Przycisk minus ukrywa okno,
a krzyżyk zamyka edytor. Statystyki znajdziesz w Mission.
W Mission wpiszesz nazwę, nagrodę i opis. Po prawej znajdziesz
przewijane statystyki misji. Saved missions otwiera bibliotekę z wyszukiwaniem
po nazwie misji lub autorze. Lobby znajdziesz w menu głównym pod Co-op.
W zakładce Settings w edytorze ustawisz pogodę, godzinę, zegar misji i dźwięk.
W lewej kolumnie World między Snow mode a Waypoint guides włącz
„Show mission time on completion”, żeby po ukończeniu misji wszyscy gracze
zobaczyli czas pod napisem „Mission passed”. W stylu Classic opcję znajdziesz
pod Timed Mission. Zapisuje się razem z misją i domyślnie jest wyłączona.
Czas liczy się od pierwszego celu. Wznowienie przywraca czas zapisany
w punkcie wznowienia, a rozpoczęcie misji od nowa zeruje licznik.

W zakładce Pick-ups pole Spawn ID znajduje się pod Ammo, nad listą typów.
Przyciski Place pick-up, Edit selected i Delete są w jednym rzędzie.
W Player ustawisz pozycję startową przez Starting point. Pod podglądem
postaci znajdziesz dane gracza i listę wyposażenia.

W Actors wyszukasz aktora po nazwie, ID lub modelu.
Add actor otwiera przeglądarkę skinów, a po wyborze rozpoczyna umieszczanie.
Skin istniejącego aktora zmienisz przez Select skin w prawym panelu.
Move ustawia pozycję i obrót.
Zaznacz aktora i edytuj pola po prawej. Apply changes zapisuje zmiany,
a Cancel przywraca dane zaznaczonego aktora. Przed zmianą zaznaczenia
lub zakładki zatwierdź albo anuluj edycję.

W Vehicles wybierz Browse vehicles, aby wybrać i umieścić nowy pojazd.
Wyszukiwarka nad listą filtruje pojazdy już umieszczone w misji.
Po zaznaczeniu pojazdu jego właściwości i bagażnik edytujesz po prawej,
a Apply changes zapisuje zmiany. Workshop pozwala zmieniać wygląd
oraz stan drzwi i paneli.
Narzędzia trasy znajdują się w sekcji Vehicle route.

Nowe cele i kooperacja
- W Objectives > Vehicles > Place player in vehicle pole Player określa,
  kogo przenieść. Gracz 1 to host, także w trybie solo. Goście dostają
  numery 2–4 według kolejności zaproszeń wśród osób, które dołączyły.
  Numery widać w lobby. Po starcie misji pozostają stałe, także po
  rozłączeniu, powrocie do gry i ponowieniu misji.
  * Team (host first) daje hostowi miejsce wybrane w Seat. Goście zajmują
    wolne miejsca pasażerów. Kto się nie zmieści, stanie obok auta.
    To domyślne ustawienie dla starszych misji.
  * Wybierz numer 1–4, aby przenieść tylko tę osobę do auta z pola Vehicle.
    Jeśli tego gracza nie ma, gra przechodzi do następnego celu.
  * Separate vehicles przypisuje hostowi auto z pola Vehicle. Dla graczy
    2–4 wybierz inne pojazdy lub Skip, aby pominąć daną osobę.
    Ustaw Seat na Driver, żeby każdy prowadził własne auto. Ustawienie
    miejsca jest wspólne dla wszystkich przypisanych pojazdów.
  Jeśli prowadzić ma NPC, wybierz Passenger 1 lub inne miejsce pasażera.
  Zajęte przez NPC miejsce nie zostanie zwolnione na potrzeby teleportu.
- W Objectives > Events wybierz Parallel objectives. Ustaw dwa zadania,
  ich typy i identyfikatory elementów. Misja przejdzie dalej po ukończeniu
  obu zadań w dowolnej kolejności. Użycie obiektu wymaga E w jego pobliżu.
  Dla zadania Checkpoint zamiast ID wpisz współrzędne i wnętrze lub użyj
  Here przy polu X, żeby pobrać pozycję gracza. Wartość -1 oznacza wnętrze
  startowe misji. Oba zadania mogą być checkpointami w różnych miejscach.
  W kooperacji każdy punkt może zaliczyć inny gracz, pieszo lub pojazdem.
- Collect mission item umieszcza przedmiot na mapie. Deliver mission item
  wskazuje punkt dostawy dla tego samego ID. Tylko nosiciel może dostarczyć
  przedmiot. Upuszczony przedmiot odzyskuje się klawiszem E. Aby otworzyć
  bramę po dostawie, ustaw jej Hide at na numer celu dostawy.
- W kooperacji podejdź do powalonego gracza i naciśnij E w ciągu 25 sekund.
  Jeśli nikt nie może podnieść drużyny albo minie czas na ratowanie hosta,
  misja kończy się porażką.
- Set respawn zapamiętuje stan misji przed kolejnym celem. Wybierz nazwę
  automatyczną (Objective N) lub Custom name i wpisz własną nazwę.
  W celu Checkpoint te opcje znajdziesz na liście Respawn on completion.
  Disabled pozostawia poprzedni punkt wznowienia bez zmian.
  Po porażce host naciska R, aby
  wznowić od ostatniego punktu, T, aby zacząć od początku, lub N, aby wyjść.
  Bez punktu wznowienia R uruchamia misję od początku.

Przewijanie i edycja misji
- W Modern ustaw kursor nad listą, żeby przewinąć ją o jeden wiersz.
  Prawy panel właściwości przesuwa się o 14 pikseli przed skalowaniem,
  a przy końcu i początku formularza o 9. Dłuższy odcinek możesz pokonać,
  przeciągając suwak. Jeśli lista rozwijana jest otwarta, kółko obsługuje ją.
- Rozwinięcie sekcji i Apply changes zachowują pozycję w prawym panelu.
  Po zaznaczeniu innego wpisu zobaczysz początek formularza. Zmiana misji
  czyści pola wyszukiwania. Cofanie i ponawianie zmian zachowuje filtry.
- W Classic kółko zmienia zaznaczoną pozycję. W obu stylach edytor pomija
  powtórzenia w tym samym kierunku przez 60 ms. Możesz od razu przewinąć
  w przeciwną stronę.
- Przed zapisem, testem i zmianą misji zatwierdź lub anuluj zmiany w panelu
  aktora, pojazdu, przedmiotu lub obiektu. Gdy wpisujesz tekst, Delete
  i skróty schowka działają w polu tekstowym. Po wyjściu z pola Ctrl+Z
  cofa zmianę w misji, a Ctrl+Y ją ponawia.
- Przyciski Up i Down oraz przeciąganie celów aktualizują numery etapów,
  w tym moment wyciszenia i wznowienia muzyki. Gdy aktor miałby zniknąć
  przed wykonaniem kroku sekwencji, najpierw popraw numery etapów.
- Nowy cel wyścigu pojawia się po nagraniu trasy. Możesz przerwać nagranie
  bez dodawania celu. Aby zastąpić nagranie ręcznie ustawionymi punktami,
  wyczyść trasę w szczegółach celu i zatwierdź zmianę.
- Przed zmianą modelu auta sprawdź miejsca aktorów i graczy w trybie
  kooperacji. Jeśli nowy model ma za mało miejsc, edytor wskaże konflikt.
  Aktora przyklejonego do auta przestawisz przez Glue position.
- Go to uwzględnia aktualne położenie aktora w aucie, naczepy i obiektu
  na pojeździe. Settings → World → Waypoint guides pozwala ukryć linie
  nagranych tras oraz znaczniki punktów.
- W panelu przedmiotów pole Model ID zależy od wybranego typu. Po powrocie
  do Object odzyskasz ręcznie wpisany numer modelu.
- Polecenie /dyomdraft wyświetla do pięciu ostatnich poprawnych szkiców.
  Wpisz /dyomdraft 1, aby otworzyć najnowszy szkic jako kopię.

Obiekty
- Lista umieszczonych obiektów po lewej i katalog modeli po prawej
  przewijają się niezależnie.
- Zakładka Objects pozwala umieszczać obiekty na mapie. Cele kategorii
  Objects można łączyć w jednej misji z pojazdami z warsztatu.

Warsztat pojazdu
- W Vehicles zaznacz pojazd i kliknij Workshop.
- Przeciągnij myszą, aby obrócić model. Kółko przybliża i oddala widok.
  Możesz też włączyć Auto rotate. Punkty na modelu wybierają kategorię
  lub otwierają maskę, bagażnik albo drzwi. Zatwierdzenie zachowuje ich stan
  po edycji istniejącego auta i po postawieniu nowego.
- Body paint, Accent paint i Headlights pokazują próbki kolorów.
  Custom RGB pozwala podać własny kolor. Paintjobs zawiera malowania
  dostępne dla danego modelu.
  Lista kategorii pokazuje wszystkie sloty części zgłaszane przez MTA
  dla tego pojazdu. Możesz również ustawić własny tekst tablicy.
- Apply zatwierdza zmiany w edytorze. Zapisz misję, aby trafiły do JSON-a.
  Cancel lub U zamyka podgląd bez zapisywania zmian z warsztatu.
- Move vehicle w Vehicles lub Edit selected pozwala wskazać nowe miejsce
  celownikiem. Lewy przycisk zatwierdza, kółko obraca, a prawy przycisk
  lub U anuluje. Przestawienie pojazdu zmienia jego pozycję startową.
  Waypointy i nagrane trasy zachowują swoje współrzędne.
- Przyciski Clone vehicle i Clone actor usunięto, aby kopiowanie działało
  tak samo w każdej liście edytora. Duplicate w menu prawego przycisku
  wstawia kopię poniżej ostatniego zaznaczonego wiersza. Aby wybrać inne
  miejsce, użyj Copy i Paste lub skrótów Ctrl+C i Ctrl+V.
  W miejscu Clone vehicle jest teraz Draw route (freecam).

Ekwipunek w bagażniku
- W Vehicles > Edit selected przewiń do sekcji Trunk i zaznacz Enable trunk.
  Przykładowe obsługiwane modele to Sentinel (405), Solair (458) i Rancher (489).
- W sześciu slotach wybierz Empty, Health, Armour lub broń. Pole obok slotu
  określa punkty zdrowia, pancerza lub amunicję. Czas uzupełniania 0 oznacza
  jednorazową zawartość. W tej samej sekcji ustawisz blokadę, marker,
  ukrywanie markera pustego bagażnika i automatyczne zamykanie po odejściu.
- Warianty z folderu weapons pojawiają się na liście po odświeżeniu plików
  misji. Broń zachowuje wygląd i amunicję także po przekazaniu przez bagażnik
  drugiemu graczowi. Zwykła broń tego samego typu uzupełnia amunicję.
- W misji podejdź pieszo do tyłu zaparkowanego pojazdu i naciśnij E.
  Kliknij zajęty slot, aby wyjąć przedmiot. Zastąpienie broni wymaga ponownego
  kliknięcia. Aby włożyć aktualnie trzymaną broń wraz z amunicją, wybierz pusty
  slot. Najechanie na slot lub przedmiot zapala światło pod modelem. Można też kliknąć
  bezpośrednio model 3D, aby go zabrać.
- Pozycje kamery i przedmiotów można dostroić dla konkretnego modelu auta
  w tabeli modelLayouts w client/vehicle_trunk.lua.
- W edytorze pojazdu zakładka Trunk zawiera ustawienia i sześć slotów.
  Pole pod każdym przedmiotem określa amunicję albo punkty zdrowia lub pancerza.
- Bagażnik zamyka się po odejściu od pojazdu. Możesz go też zamknąć prawym
  przyciskiem myszy.
- W kooperacji wszyscy korzystają z tych samych sześciu slotów. W danej chwili
  bagażnik może przeglądać jedna osoba. Punkt wznowienia przechowuje stan slotów.

Zmiany w 0.3.4.8
- Gość, który zginie, pozostaje w drużynie jako obserwator do ponowienia
  przez hosta. Pozostali mogą dalej zaliczać cele drużynowe.
- Friendly z Behaviour ustawionym na Ally Follow ma opcję Follow into
  vehicle. Aktor podbiega do pojazdu hosta i zajmuje wolne miejsce
  pasażera, gdy pojazd stoi lub porusza się powoli.
- Player animation domyślnie przepuszcza misję dalej. Gdy następnym
  celem jest Cutscene, animacja zaczyna się wraz z nią. Wait for animation
  wstrzymuje przejście do następnego celu do końca animacji.
- Collect pick-ups usuwa oznaczenia zebranych przedmiotów osobno dla
  każdego uczestnika.

Numeracja poprawek
Każda kolejna poprawka zwiększa ostatni człon wersji o 1. Po 0.3.4.1
następują 0.3.4.2, 0.3.4.3 itd. Numer aktualizujemy w meta.xml i w nazwie
katalogu wydania zawierającego paczkę dyom_mta.zip.

Foldery misji i import
- Zapis w edytorze tworzy missions/nazwaAutora_nazwaMisji/mission.json
  w rozpakowanym resource dyom_mta. Folder zachowuje nazwę po zmianie
  tytułu w edytorze. Starsze JSON-y z missions nadal można otwierać i grać.
  Zapis własnej starszej misji przenosi ją do nowego układu.
- W Saved missions przycisk Refresh wykrywa skopiowane foldery i starsze
  pliki. Biblioteka skanuje je także przy starcie i co 10 sekund.
  Powrót folderu do tej samej lokalizacji przywraca misję z jej wpisem
  i właścicielem. Zaimportowany folder może edytować administrator albo
  konto autora zapisane w mission.json, gdy folder zaczyna się od nazwy
  tego konta. Kopię możesz zapisać przez Mission files → Save copy.
- Do folderu audio/ danej misji skopiuj pliki .mp3, .ogg lub .wav.
  Użyj Mission files → Refresh audio. Serwer wygeneruje audio/audio.xml.
  Przycisk Files obok pola dźwięku pozwala wybrać nagranie do muzyki,
  celu, cutscenki i obiektu 3D. Nadal można wpisać dotychczasowe linki.
- MTA przesyła pliki graczom na żądanie i przechowuje ich kopie lokalnie.
  Dodawanie nagrań po instalacji tej wersji działa bez restartu i osobnego
  hostingu. Limit wynosi 12 MiB na nagranie, 128 nagrań i 64 MiB audio
  na misję. Po podmianie nagrania odśwież katalog dla kolejnych uruchomień.
- Opcjonalny cover.jpg (do 512 KiB) pojawia się po wybraniu misji
  w bibliotece. Pliki subtitles/pl.json i subtitles/en.json to obiekty JSON,
  np. {"intro.line1":"Zaczynamy."}. Ustaw Translation key w celu
  obsługującym napisy. /dyomlanguage pl, en lub auto zmienia język gracza.
  Pliki w subtitles/ mają pierwszeństwo przed tymi samymi kluczami w starszym
  folderze text/. Przy braku tłumaczenia gra wyświetla tekst z celu.
- Check mission files zgłasza brakujące przypisania. Export ZIP zapisuje
  paczkę na serwerze w exports/. Rozpakuj zawarty w niej folder do
  missions na innym serwerze i użyj Refresh w Saved missions.
  Save copy kopiuje też pliki misji. Zapis i nagrody zachowują kontrolę
  uprawnień serwera.

Instalacja
1. Przed aktualizacją zrób kopię katalogów missions i legacy, index.json,
   wszystkich plików mission_library_v2.json* oraz konfiguracji MTA.
   Skopiuj zawartość folderu z meta.xml do mods/deathmatch/resources/dyom_mta.
   W archiwum Source code (zip) pomiń TRAFFIC/, tests/ i index.json.
   Gotowa paczka dyom_mta.zip już pomija te pliki.
   Bezpośrednio w tym katalogu powinien znajdować się meta.xml.
   Zachowaj swoje misje. Serwer potrzebuje prawa zapisu w katalogu.
2. Wyłącz inne tryby gry i skrypty przejmujące logowanie, spawn lub kamerę.
   W mtaserver.conf ustaw startup="0" dla play, scoreboard i innych kolidujących
   zasobów. Do automatycznego startu dopisz w konfiguracji serwera
   <resource src="dyom_mta" startup="1" protected="0" />
   Jeśli scoreboard już działa, wykonaj w konsoli stop scoreboard.
   DYOM blokuje jego ponowny start. Z prawem function.stopResource
   może też zatrzymać go automatycznie przy starcie DYOM.
3. W konsoli serwera wykonaj poniższe polecenia. Jeśli wyłączasz rejestrację,
   pomiń przyznawanie function.addAccount. Zmień dyom_mta na nazwę swojego
   katalogu, jeżeli jest inna.

   refresh
   aclrequest allow dyom_mta function.addAccount
   start dyom_mta

   Przy aktualizacji działającego trybu użyj restart dyom_mta.
   Nie trzeba dodawać zasobu do grupy Admin. Osobne uprawnienie
   function.fetchRemote służy do pobierania losowych misji Legacy.
4. Połącz się i zaloguj na lokalne konto MTA lub utwórz nowe.
   Wybierz Edytor misji albo użyj /dyom.
   /missions otwiera bibliotekę, a /exitmission przerywa bieżącą misję.
   1 (nad literami) przełącza kursor i chodzenie bez ukrywania HUD-u edytora.
   Skrót działa, jeśli klawisz jest wolny.
   Przeciągnij tytuł Mission Editor, aby przesunąć okno.
   W zakładce Player ustawisz wygląd, zdrowie, pancerz i wyposażenie postaci.
   Przycisk Equipped wybiera przedmiot trzymany na początku misji: lewy
   przycisk myszy przechodzi do następnego, prawy do poprzedniego.

Skróty edytora (domyślne)
- F1 wraca do menu głównego z edytora, biblioteki i DYOM Legacy. W trakcie
  misji lub testu naciśnij F1 ponownie w ciągu 8 sekund. Wyjście hosta
  kończy sesję dla wszystkich. F4 kończy test i przywraca edytor.
- F7 domylnie włącza lub wyłącza edytor (tak jak /dyom).
- U domyślnie pokazuje lub chowa menu podczas edycji. Skrót zmienisz
  w menu głównym w Settings → Editor menu.
- Move pod Delete w menu prawego przycisku zmienia pozycję wybranego aktora,
  pojazdu, obiektu lub celu z własną pozycją. Dla cutscenki otwiera ustawianie
  kadru, a dla pozostałych celów pozwala zmienić numer na liście.

Pierwsza misja
1. W zakładce Mission wpisz nazwę. W zakładce Player wybierz Starting point.
   Wskaż miejsce w świecie, kliknij LPM i wróć do menu przez PPM lub U.
2. Umieść aktorów, pojazdy i pick-upy w ich zakładkach.
   W zakładkach Actors, Vehicles, Pick-ups i Objects zaznacz jeden wiersz.
   Zmiany w prawym panelu zobaczysz od razu na liście, np. grupę aktora,
   model pojazdu lub etap pojawienia się elementu. Apply changes zatwierdza
   zmiany w misji, a Cancel przywraca poprzedni stan.
   Action queue otwiera kolejkę akcji po zapisaniu zmian w panelu.
   Aby aktor wysiadł z auta, dodaj Exit vehicle przed krokami pieszymi.
   W Start at objective wybierz numer celu (0 = od razu), a w Delay podaj
   opóźnienie w sekundach. Aby kilka osób wysiadło razem, ustaw ten sam
   cel i opóźnienie dla każdej z nich. Aktor na piechotę pominie wysiadanie.
   Dla pozostałych elementów wybierz Edit selected, żeby ustawić szczegóły.
   W Vehicles użyj Browse vehicles, aby wybrać model nowego pojazdu.
   Opcja Arrow colour wybiera kolor strzałki. Włącz Show marker,
   aby ją pokazać. Default przywraca domyślny kolor danego typu elementu.
3. W Objectives kliknij Add objective i wybierz typ celu.
   Aktorów, pojazdy, obiekty i pick-upy wybierasz z listy elementów misji.
   W polach wielokrotnego wyboru klikaj wiersze, aby je zaznaczyć lub
   odznaczyć. Select potwierdza wybór. W celu Kill lista aktorów ma
   pierwszeństwo przed pojedynczym aktorem i grupą.
   Go to objective przenosi do celu albo w pobliże powiązanego elementu.
   Cel bez własnego miejsca korzysta z ostatniego miejsca na liście celów
   lub z pozycji startowej.
   LPM stawia cel w miejscu podglądu i otwiera jego formularz. PPM lub
   klawisz menu przerywa stawianie. W Checkpoint i Deliver vehicle użyj
   Shift + LPM, aby dodać punkt i od razu ustawiać następny. Zwykły LPM
   otworzy formularz ostatniego punktu. Up i Down zmieniają kolejność.
4. Test od razu uruchamia szkic. Save zapisuje misję w bibliotece pod jej nazwą.
   Wczytanie cudzej misji do edytora pozwala zapisać ją pod inną nazwą.

Mapa w trybie edycji
- Zielony punkt oznacza start gracza, czerwony aktora, niebieski pojazd,
  fioletowy pick-up, a złoty cel misji.
- Oznaczenia są widoczne na radarze i mapie także przy ukrytym panelu (U).

Trasy aktorów i pojazdów
- W Actors → Vehicle settings ustaw Driver AI na Follow player. Suwakiem
  Follow distance lub w polu obok wybierz odstęp między zderzakami na postoju
  (1–50 m, domyślnie 2 m). Możesz wpisać np. 7,5. W Classic użyj strzałek
  albo naciśnij spację, wpisz liczbę i zatwierdź Enterem.
  Przy większej prędkości kierowca zostawia dodatkowe miejsce na hamowanie.
  Zadanie Sequence → Drive follow player ma własny odstęp. Po wyczyszczeniu
  zadania kierowca wraca do ustawień aktora.
- Gdy kilku kierowców jedzie za graczem, pierwszy mierzy odstęp od gracza,
  a pozostali od poprzednika. Jeśli poprzednik ciągnie naczepę, odstęp
  liczy się od jej tyłu. Przy starcie pierwszeństwo ma bliższy kierowca.
  Przy różnicy do 1 m pierwszy rusza aktor z niższym ID. Kierowcy zachowują
  kolejność na zakrętach. W DYOM Legacy domyślny odstęp na postoju to 2 m.
- W Vehicles dodaj ciągnik (403, 514 lub 515) oraz naczepę (435, 450, 584
  lub 591). Wybierz naczepę i w General → Attach to wskaż ciągnik po ID.
  W Classic wybierz Edit Car → Attach to. Naczepa od razu pojawi się za
  ciągnikiem. Wybierz Apply changes, a potem Move na ciągniku, żeby przesuwać
  i obracać cały zestaw. PPM anuluje ruch. Cancel cofa zmianę podpięcia.
  Wybierz None, aby przywrócić osobne ustawienie naczepy.
  Gdy oba pojazdy pojawią się w misji, naczepa trafi za ciągnik i zostanie
  podpięta. Zostaw za nim wolne miejsce. None wyłącza automatyczne podpięcie.
  Podpięcie lub odpięcie naczepy jest zapamiętywane w punkcie kontrolnym.
- W Actors ustaw Patrol i wybierz Patrol waypoints. W Vehicles wybierz
  Record vehicle route albo Draw route (freecam), aby przygotować trasę.
- W Objectives → Vehicles → Drive route wybierz pojazd i akcję Drive.
  Carrec Path pozwala nagrać przejazd. R rozpoczyna lub wstrzymuje nagranie,
  Enter je kończy. Zatwierdź trasę przyciskiem Apply changes.
  Domyślnie kolejny cel rusza od razu. Włącz Wait for route completion,
  aby poczekać na koniec przejazdu. Przy Loop route kolejny cel ruszy
  po pierwszym pełnym okrążeniu, a pojazd będzie dalej jeździł.
- W Enter vehicle dla aktora wyłącz Wait for actor to enter, aby kolejny
  cel rozpoczął się już podczas podejścia do pojazdu. Domyślnie misja
  czeka, aż aktor zajmie miejsce.
- W Objectives dodaj Sequence dla aktora albo Drive route dla pojazdu,
  wybierz identyfikator celu i użyj Place waypoints. Kolejny Drive route
  z akcją Stop kończy jazdę.
- Lewy przycisk myszy dodaje punkt, Backspace usuwa ostatni, a prawy
  przycisk lub U kończy edycję. Pętle wymagają co najmniej dwóch punktów.
- Pojazd zwalnia i zaczyna skręcać przed zakrętem. Wysokość pojazdu,
  zawieszenie i kontakt z nawierzchnią wynikają z fizyki gry.
  Prędkość w km/h i pętlę ustawisz przez Edit selected.
- Stawiaj waypointy na przejezdnej nawierzchni. Trasa może zaokrąglać
  zakręty, więc w ciasnych miejscach zostaw odstęp od ścian i przeszkód.
- Sekcja Mission statistics w zakładce Mission pokazuje sumę punktów i wykorzystanie limitu każdej trasy.

Animacje i wygląd
- Początkową animację ustawisz przez Actors → Edit selected. W Objectives
  wybierz Actors → Animation albo Player → Player animation, aby odtworzyć
  animację w określonym momencie i ustawić czas trwania.
- Actors → Edit selected → Action queue uruchamia maksymalnie 12 akcji
  po spawnie aktora na piechotę. Dodaj animacje i ruch w dowolnej kolejności.
  Animacja przechodzi dalej po ustawionym czasie. Ruch kończy się po dojściu
  do ostatniego waypointa lub po opcjonalnym limicie czasu.
  Wybierz Place waypoints w kolejce, aby ustawić trasę konkretnego kroku.
  Po zakończeniu kolejki wraca zwykłe AI. Cel przypisujący aktorowi nowe
  zadanie lub ruch może zakończyć kolejkę wcześniej.
- Player → General zawiera punkt startowy, zdrowie, pancerz i wyposażenie.
  Godzinę i minuty rozpoczęcia misji ustawisz w Settings obok pogody.
- W Player → Appearance kliknij część ciała CJ-a albo wybierz kategorię
  z listy, aby przybliżyć widok. Przy tatuażach postać obraca się odpowiednią
  stroną do kamery. Previous / Next zmienia ubranie bez zmiany kadru.
  Ubrania, Fat i Muscle są dostępne dla skina 0. Zmiana skina zachowuje
  ustawienia CJ-a.
- Przeciągnij postać, aby ją obrócić. Kółko myszy zmienia przybliżenie.
  Prawy przycisk myszy lub Full body pokazuje całą sylwetkę. Reset view
  ustawia postać przodem bez zmiany przybliżenia.
- Po wybraniu Walking style postać przez dwie sekundy chodzi w miejscu.
  Reset appearance przywraca domyślną sylwetkę, ubrania i styl chodu CJ-a.
- Player → Skills pozwala zmieniać kondycję i poziomy umiejętności.
  Wybierz Manual, aby użyć suwaka lub wpisać dokładną wartość od 0 do 1000.
- W Vehicles → Edit selected można wybrać podstawowy i dodatkowy kolor.
- Change time / weather w kategorii Events zmienia pogodę, godzinę albo oba
  ustawienia. Wybierz Unchanged dla pogody lub wpisz -1 w polu godziny,
  jeśli dane ustawienie ma pozostać bez zmian.

Etapy i cele
- Spawn on objective = 0 umieszcza element przed pierwszym celem. Wyższy
  numer pojawia się na początku wskazanego celu, licząc od 1.
- Hide after objective i Protect through objective odnoszą się do końca
  wskazanego celu. 0 wyłącza warunek. Po upływie ochrony aktor znów otrzymuje
  zwykłe obrażenia. Must survive chroni aktora przez całą misję.
- Przy zmianie kolejności, wstawianiu i usuwaniu celów edytor przelicza
  numery etapów, również początek sekwencji aktora i jej poszczególne kroki.
  Przed usunięciem używanego celu zmień odwołania do niego.
- Cele odwołują się do numerów widocznych w zakładkach aktorów, pojazdów
  i pick-upów. Wpisz np. 1,3, żeby wymagać dwóch pick-upów.
- Przedmiot z odnowieniem nadal liczy się do celu po pierwszym podniesieniu.
  W misji z edytora Checkpoint z opcją Require driver zalicza się też
  pasażerom, jeśli prowadzi uczestnik misji.
- W celach Enter i Warp z edytora opcje pozostania w pojeździe i drive-by
  obowiązują przez kolejny cel. W Deliver obowiązują od zajęcia miejsca
  kierowcy do dostarczenia pojazdu. W Legacy tryb drive-by blokuje ręczne
  wysiadanie do czasu opuszczenia pojazdu przez skrypt lub końca misji.
- W celu wsiadania aktora domyślnie podchodzi on do drzwi pieszo, a misja
  czeka na wejście. Wybierz instant, żeby umieścić go na fotelu od razu.
- W Optional: Actors wybierz Photograph dead actor, ustaw ID aktora i zasięg
  aparatu. Ciało musi pozostać na mapie do końca tego celu. Ustaw Hide after
  objective na 0 lub numer celu ze zdjęciem. Zdjęcie żywego aktora nie liczy się.
- W Photograph dead actor i Photograph vehicle zapewnij graczowi aparat
  w ekwipunku lub jako pick-up. Wyceluj w oznaczony obiekt i zrób zdjęcie.
- W celach Follow discreetly utrzymuj się między
  ustawionymi odległościami.
  Move forward ustala prosty odcinek ruchu od pozycji i kierunku celu.
  Dla pojazdu wyznacz go na przejezdnym odcinku drogi. Dystans 0 zostawia
  ruch celu jego bieżącemu zachowaniu.

Cutscenki (cel Cutscene)
- W MTA:SA DYOM i DYOM Legacy krótkie naciśnięcie spacji pomija jedno ujęcie.
  Gdy po nim są kolejne cutscenki, przytrzymaj spację przez 1,5 sekundy,
  aż wypełni się obwódka koła. Pominiesz całą serię do następnego celu.
  Puszczenie spacji w trakcie wypełniania anuluje pomijanie serii.
  W co-opie tylko host może pomijać ujęcia i serie. Pozostali widzą postęp.
- Dodaj cel Cutscene w zakładce Objectives i ustaw tryb kamery, czas trwania
  i napisy. Set camera position otwiera wolną kamerę dla trybów z kadrem.
  Po ustawieniu kadru wrócisz do okna edycji. Apply changes zapisuje zmiany.
  Przycisk Camera na liście celów służy do szybkiej zmiany kadru. Preview
  odtwarza ujęcie, a Backspace przerywa podgląd.
- Wolna kamera: mysz obraca widok, W A S D poruszają, Spacja i LCtrl zmieniają
  wysokość, LShift przyspiesza, LAlt zwalnia. Puszczenie Entera zatwierdza klatkę,
  Backspace albo prawy przycisk myszy anuluje przy zamkniętym menu.
- W trybie Linear wybierz Linear moves (1–8), a potem Set camera position.
  Dla trzech ruchów zatwierdź kolejno cztery punkty. Czas Duration dzieli się
  równo między ruchy. Zmiana liczby ruchów wymaga potwierdzenia nowej trasy.
  Anulowanie w dowolnym punkcie zachowuje poprzednią trasę.
- Aby poprawić jeden punkt zapisanej trasy Linear, wybierz go na liście
  Edit point i kliknij Set camera position. Enter zatwierdza tylko ten punkt.
  Prawy przycisk myszy lub Backspace anuluje zmianę kadru. Wybierz Entire path,
  jeśli chcesz ustawić całą trasę lub zmienić liczbę ruchów.
- Preview w oknie edycji odtwarza całą scenę z bieżącymi zmianami i pokazuje
  numery punktów bieżącego odcinka. Po zakończeniu albo przerwaniu podglądu
  klawiszem Backspace wrócisz do edycji. Zapisz zmiany przez Apply changes.
- Field of view określa początkowy kąt widzenia, a End FOV końcowy (20–120°).
  Wartość 0 w End FOV oznacza taki sam kąt jak na początku. Kółkiem myszy
  ustawisz kąt osobno dla każdego punktu. Mniejszy kąt daje zbliżenie.
- Ease in & Ease out łagodnie rozpędza i wyhamowuje kamerę przy każdym
  punkcie. Wyłącz tę opcję, aby kamera przechodziła przez punkty bez zwalniania.
- Na początku cutscenki zatrzymywana jest postać na piechotę albo pojazd,
  którym kieruje gracz. Sterowanie wraca po zakończeniu sekwencji.
- U otwiera lub zamyka menu podczas pracy wolnej kamery. Przy zamkniętym
  menu lewy przycisk myszy przenosi postać do aktualnej pozycji kamery.
- Tryby: static (stała kamera), linear (ruch między punktami),
  follow actor i follow player (stała kamera śledzi cel wzrokiem),
  actor first person, actor third person, player first person
  i player third person (widok z oczu lub zza pleców).
- W trybach aktora wybierz aktora z listy Actor ID. Musi być dostępny
  na etapie cutscenki.
- W zakładce Effects opcja Show view cone in editor pokazuje przy każdej
  kamerze fioletowy obrys kadru. Strzałki łączą kolejne punkty ujęcia.
  Dla trybów śledzenia podgląd korzysta z pozycji postaci w edytorze.
- Po upływie Duration następuje kolejny cel. Napisy pojawiają się na dole
  ekranu przez całe ujęcie.
- Podczas cutscenki gracz nie steruje postacią, nie traci zdrowia, a HUD jest
  ukryty. Kamera powinna znajdować się blisko akcji, bo daleko od gracza świat
  może się nie wczytać.

GUI Editor 3.1.3
Układ jest w client/editor_layout.lua. Przy uruchomionym guieditor użyj
/guied → menu kontekstowe → Load Code → Paste Code, wklej zawartość pliku
i wybierz Load this code. Żeby dostosować działające kontrolki wraz z ich
rozmieszczeniem, otwórz /dyom i w menu GUI Editora użyj Load GUI, po czym
wskaż okno Mission Editor. GUI Editor służy do projektowania panelu.
Do uruchomienia misji wystarczy dyom_mta.

Uprawnienia serwera
- Jetpack włączasz ręcznie w F2. Narzędzia w prywatnej sesji edytora
  i teście szkicu są dostępne bez uprawnień Admin i bez ACL editorJetpack.
- Prawo ACL resource.dyom_mta.reward zatwierdza wypłaty w trakcie zapisu
  misji przez jej autora. Uruchomienie szkicu przez Test nie wypłaca nagrody.
- Każda sesja ma własny wymiar i jeden wspólny zestaw aktorów, pojazdów i celów.

Kooperacja dla 2–4 graczy
1. Gracze muszą być na tym samym serwerze i poza pojazdem. Host otwiera
   Kooperację (Co-op) w menu głównym, wybiera zapisaną misję i gracza,
   a następnie klika Zaproś (Invite). Może zaprosić do trzech gości.
   Wróć zachowuje lobby. Gospodarz może je zamknąć przyciskiem Anuluj lobby,
   a gość może wyjść przez Opuść lobby. Obie czynności wymagają potwierdzenia.
2. Goście widzą okno z nickiem hosta i nazwą misji. Mają 60 sekund na
   przyjęcie lub odrzucenie zaproszenia. Nadal działają polecenia /dyomjoin
   i /dyomdecline. Polecenie /dyomdecline pozwala też opuścić lobby,
   a u hosta zamyka je dla wszystkich.
   Lista Co-op lobby pokazuje, kto otrzymał zaproszenie i kto dołączył.
3. Host klika Start co-op lub wpisuje /dyomstart. Misję zaczynają host
   i goście, którzy zaakceptowali zaproszenia. Host zachowuje skin z misji.
   Panel Skiny graczy znajdziesz w Kooperacji, DYOM Legacy i /dyomlegacy.
   Jeszcze przed zaproszeniem gości możesz ustawić osobno graczy 2–4.
   * Domyślny z misji pozwala gościowi samemu wybrać skin. Bez wyboru
     gość dostaje skin z misji. Gdy host gra jako CJ, gość zachowuje
     swój dotychczasowy skin, jeśli jest inny niż CJ.
   * Losowy skin losuje postać GTA dla jednego gracza przy starcie.
   * Wybierz skin otwiera katalog aktorów z podglądem 3D. Modele z zakładki
     Mission skins pochodzą z actors/ w folderze wybranej misji. Dla misji
     Legacy, również losowanych online, umieść pary plików DFF i TXD
     o tej samej nazwie w legacy/actors/ w zasobie serwera.
   * Ustawienie gospodarza blokuje zmianę przez gościa. Opcja Losowe skiny
     dla gości tymczasowo zastępuje indywidualne wybory. Odznacz ją,
     aby je przywrócić. Przywróć domyślne usuwa też wybory samych gości.
   Gra zapamiętuje przydzielone skiny przy ponowieniu misji i powrocie
   do gry. Cele misji nadal mogą zmienić wygląd postaci.
4. Każdy ma własne pick-upy. Jeśli cel wymaga zebrania pick-upów, każdy
   uczestnik musi zebrać własną kopię. Każdy musi odwiedzić checkpoint
   przynajmniej raz. Komunikat Waiting for pokazuje, na kogo czeka
   drużyna. Przy wymaganym pojeździe liczą się też pasażerowie,
   jeśli prowadzi uczestnik misji.
5. Wszyscy widzą te same cele i cutscenki. Kamera gracza śledzi hosta.
   Postacie, broń i standardowe nicki gości są ukryte podczas ujęcia.
   Spacja u hosta pomija ujęcie dla wszystkich.
6. /exitmission u hosta kończy sesję. Jeśli gość wyjdzie, rozłączy się
   lub zginie podczas gry, pozostali mogą grać dalej.
7. Po porażce gospodarz naciska R, aby wznowić grę od punktu zapisu,
   T, aby zacząć od początku, lub N, aby wyjść. Bez punktu zapisu R
   rozpoczyna misję od nowa. Skróty działają też w trybie solo.
   Przy włączonej wypłacie każdy uczestnik, który pozostał w misji do końca,
   otrzymuje pełną kwotę zatwierdzonej nagrody.



Ruch uliczny i piesi (0.3.6.0)
- Cel Set traffic włącza lub wyłącza ruch otoczenia. Sterowanie robi host sesji;
  pojazdy i piesi powstają na serwerze w wymiarze misji, a AI działa u hosta.
- Auta jeżdżą po prawdziwych pasach z mapy ścieżek GTA:SA (client/paths/san_andreas,
  czytane przez client/traffic_paths.lua). Planują prędkość przed zakrętami,
  skrzyżowaniami i czerwonym światłem, trzymają dystans do aut i pieszych,
  a zakleszczone, wywrócone albo zagubione auta są usuwane.
- Piesi chodzą po grafie chodników. Jezdnię przekraczają tylko na przejściach:
  czekają na światło dla pieszych albo aż nadjeżdżający pojazd przejedzie.
  Postrzeleni lub potrąceni uciekają przez kilka sekund.
- Stary plik client/vehiclenodes.lua (3,4 MB) nie jest już potrzebny i został usunięty.
- Dostroić można: CROSS_PENALTY (traffic_paths.lua) oraz ACCEL_BRAKE, ROUTE_SEGS,
  mnożnik prędkości w traffic_ai.lua.

Walka i AI aktorów / policji (0.3.7.0)
- Nowy moduł client/combat_tactics.lua (wspólny dla aktorów i policji).
- Osłony: aktorzy z bronią palną (GUARD, ALLY_HOLD, ASSAULT, ALLY_FOLLOW, a także Legacy,
  w promieniu 8 m od swojego posterunku) szukają niskiej osłony w trzech pierścieniach
  (2,5 / 4,5 / 7 m), kucają za nią i wychylają się na serię strzałów. Zajęte miejsca są
  rezerwowane, więc aktorzy nie tłoczą się w jednym punkcie. Po trafieniu szukają osłony od razu.
- Walka wręcz: aktor biegnie do celu, a potem dalej naciska do przodu i wyprowadza
  ciosy impulsami (poprzednio bił tylko w ruchu). Dotyczy aktorów, Legacy i policji (pałka).
  Aktorzy bez amunicji przechodzą na pięści.
- Policja: piesi funkcjonariusze z bronią używają osłon i strzelają seriami, a nie stoją w otwartym
  polu; policjanci wysiadają z auta po jego zatrzymaniu (jedno naciśnięcie, bez przełączania
  wsiąść/wysiąść); w trakcie cutscenki policja nie działa.
- Co-op: syncer prowadzi walkę, a pozostali gracze widzą ciosy (ruch + uderzenia są
  przekazywane także dla jednostek policji).
- 0.3.7.1: osłony pełne (mury, rogi, auta) - aktor chowa się za nimi i wychyla na bok tylko na czas
  serii; szersze wyszukiwanie osłon (pierścienie 2 / 3,5 / 5,5 / 8 m, 16 kierunków).
- 0.3.7.2: obiekty ustawione w edytorze DYOM są traktowane jako osłony: aktor i policjant
  stają po przeciwnej stronie obiektu względem celu (pomijane są obiekty bez kolizji, zniszczone,
  wybuchowe oraz niższe niż 0,8 m). Wolno z nich korzystać w promieniu 14 m.
- 0.3.7.3: osłona jest "zobowiązaniem" - sprawdzana rzadziej (co 4-5 s), porzucana dopiero gdy
  jest bezużyteczna dwa razy z rzędu, a szukanie nowej po trafieniach dopiero po 3 trafieniach
  w 5 s. Wychylanie zza pełnej osłony trwa dłużej (ok. 4 s w otwartym, 2 s schowany).

0.3.8.0 - naturalniejsze strzelanie, rzadsze osłony, szarże, policja
- Strzelanie: serie z pauzami (automaty trzymają ogień 0,5-1,3 s, reszta broni strzela w równych
  odstępach zależnych od typu), krótkie "złożenie się" przed serią; celniejsi strzelcy robią krótsze
  pauzy. Zamiast losowania co 200 ms.
- Osłony: aktor chce osłony tylko czasem (ok. 30% szans co 9 s, 45% dla GUARD/ALLY_HOLD) albo po
  dwóch trafieniach w 5 s; potem trzyma ją aż do końca walki. Parametr: coverChance w actors.lua.
- Szarża: wrogowie bardzo rzadko (ok. raz na kilkadziesiąt sekund, częściej gdy gracz chowa się za
  osłoną w odległości do 16 m) rzucają się na gracza na 3,5-5,5 s, po czym wracają do walki.
- Policja: nie szuka osłon; strzela rzadziej (dłuższe pauzy); pałką uderza co ok. 1,7 s.
- 0.3.8.1: po postawieniu checkpointu w świecie edytor otwiera się z zaznaczonym celem, ale
  okno edycji celu nie otwiera się już samo (Edit otwiera je ręcznie).

Kopie robocze i odzyskiwanie
- Edytor zapisuje lokalnie pięć ostatnich różnych wersji projektu, wspólnie
  dla wszystkich misji. Zapis co 30 sekund obejmuje zatwierdzone zmiany
  i pola misji. Zastosuj zmiany w panelach przed wyjściem.
- /dyomdraft wyświetla listę. /dyomdraft 1 otwiera najnowszą kopię,
  /dyomdraft 2 poprzednią itd. Przed zapisem wybierz nową nazwę.
  Kopia nie zawiera zewnętrznych plików audio, obrazów i tłumaczeń.
- Gdy są niezapisane zmiany, powtórz zamknięcie lub zmianę projektu
  w ciągu 8 sekund albo zapisz misję przez Ctrl+S.
- Serwer odzyskuje indeks z mission_library_v2.json.recovery. Gdy obie
  wersje są uszkodzone, blokuje zapis. W konsoli serwera wpisz dyomrebuild,
  aby zachować uszkodzone pliki z końcówką .damaged i przeskanować missions.
  Odbudowa wykorzystuje index.json i dane zapisane w plikach misji.
  Informacje dostępne wyłącznie w utraconym indeksie mogą przepaść.
