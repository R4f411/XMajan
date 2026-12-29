# XMajan: mahjong dla macOS

Opis po angielsku: [README.md](README.md)

Wymagania: macOS 11 lub nowszy, na Macu z Apple silicon albo z procesorem Intel.

## Gotowa aplikacja

1. Na stronie [najnowszego wydania](https://github.com/R4f411/XMajan/releases/latest) pobierz z listy **Assets** plik `XMajan-<wersja>.zip` i rozpakuj go.
2. Przeciągnij `XMajan.app` do folderu Aplikacje.
3. Uruchom grę. Za pierwszym razem macOS ją zablokuje, bo aplikacja nie jest notaryzowana przez Apple:
    - **macOS 15 Sequoia lub nowszy:** kliknij **Gotowe**, otwórz **Ustawienia systemowe > Prywatność i ochrona**, przewiń w dół i kliknij **Otwórz mimo to** przy komunikacie o XMajan, a potem potwierdź.
    - **macOS 14 Sonoma lub starszy:** kliknij aplikację z wciśniętym klawiszem Control, wybierz **Otwórz** i jeszcze raz kliknij **Otwórz**.

Wystarczy zrobić to raz.

## Budowanie ze źródeł

1. Rozpakuj archiwum z kodem źródłowym.
2. Otwórz Terminal, wpisz `bash ` (ze spacją), przeciągnij na okno plik `build.sh` i naciśnij Enter.
3. Gra uruchomi się sama. Gotowy `XMajan.app` możesz przenieść do folderu Aplikacje.

Potrzebne są darmowe Command Line Tools od Apple. Jeśli ich nie masz, skrypt sam otworzy instalator.

Projekt otworzysz też w Xcode: File > Open, plik `Package.swift`.

## Aktualizacja

Pobierz nową wersję gotowej aplikacji albo zbuduj ją skryptem `build.sh` z nowego folderu i podmień `XMajan.app` w Aplikacjach. Statystyka i ustawienia zostają.

## Wydanie na GitHubie

`release.sh` buduje aplikację dla Apple silicon i Intela i pakuje ją do pliku `XMajan-<wersja>.zip`. Ten plik dodajesz do nowego wydania w zakładce Releases.

## Pliki

- `Sources/XMajan/Model.swift`: zasady, rozdawanie, punktacja
- `Sources/XMajan/BoardView.swift`: plansza i animacje
- `Sources/XMajan/Views.swift`: menu plansz, pasek stanu, porady
- `Sources/XMajan/Dialogs.swift`: opcje, statystyka, wygląd, pomoc
- `Sources/XMajan/App.swift`: przebieg gry i menu programu
- `Sources/XMajan/Store.swift`: ustawienia, statystyka, zapis gry
- `Sources/XMajan/Language.swift`: języki gry (polski i angielski)
- `Sources/XMajan/Resources/`: grafika, dźwięki i układy plansz
- `build.sh`: budowanie i uruchamianie gry
- `release.sh`: paczka z aplikacją do wydania na GitHubie
- `docs/`: obrazki do opisu na GitHubie

## Licencja

MIT, zob. plik [LICENSE](LICENSE). Licencja obejmuje kod i grafikę.
