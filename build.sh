#!/bin/bash
# Buduje XMajan.app w tym folderze i uruchamia gre.
# Builds XMajan.app in this folder and opens the game.
cd "$(dirname "$0")" || exit 1

# Komunikaty po polsku, jesli macOS jest ustawiony na polski, w innym razie po angielsku.
# Messages are in Polish if macOS is set to Polish, otherwise in English.
UI_LANG=$(defaults read -g AppleLanguages 2>/dev/null | tr -d ' "(),\n' | cut -c1-2)
msg() { if [ "$UI_LANG" = "pl" ]; then echo "$1"; else echo "$2"; fi; }

if ! xcode-select -p >/dev/null 2>&1; then
    msg "Potrzebne sa narzedzia Apple (darmowe). Zaraz pojawi sie okno instalacji." \
        "Apple's Command Line Tools are needed (free). An installation window will open."
    msg "Po jej zakonczeniu uruchom ten skrypt jeszcze raz." \
        "When the installation is done, run this script again."
    xcode-select --install
    exit 1
fi
APP="XMajan.app"
LOG="build.log"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
msg "Kompiluje, to potrwa okolo minuty..." "Building, this takes about a minute..."
if ! xcrun --sdk macosx swiftc -O -swift-version 5 \
        -target "$(uname -m)-apple-macosx11.0" \
        Sources/XMajan/*.swift \
        -o "$APP/Contents/MacOS/XMajan" > "$LOG" 2>&1; then
    grep -E "error:" "$LOG" || cat "$LOG"
    echo
    msg "Kompilacja sie nie udala. Pelny opis bledow jest w pliku $LOG." \
        "The build failed. The full error log is in $LOG."
    msg "Mozesz zglosic problem w zakladce Issues na GitHubie i dolaczyc ten plik." \
        "You can report the problem under Issues on GitHub and attach this file."
    exit 1
fi
cp Info.plist "$APP/Contents/Info.plist"
cp xmajan.icns "$APP/Contents/Resources/xmajan.icns"
# Grafika, dzwieki i plansze trafiaja prosto do Contents/Resources.
# Artwork, sounds and board layouts go straight into Contents/Resources.
cp -R Sources/XMajan/Resources/. "$APP/Contents/Resources/"
xattr -cr "$APP"
codesign --force --sign - "$APP" >/dev/null 2>&1
# Odswiezenie ikony w Finderze i Docku / Refresh the icon in Finder and the Dock
touch "$APP"
LSREG="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
[ -x "$LSREG" ] && "$LSREG" -f "$APP" >/dev/null 2>&1
msg "Gotowe: $(pwd)/$APP" "Done: $(pwd)/$APP"
open "$APP"
