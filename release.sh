#!/bin/bash
# Buduje XMajan.app dla Apple silicon i Intela i pakuje go do wydania na GitHubie.
# Builds XMajan.app for Apple silicon and Intel and packs it for a GitHub release.
cd "$(dirname "$0")" || exit 1

# Komunikaty po polsku, jesli macOS jest ustawiony na polski, w innym razie po angielsku.
# Messages are in Polish if macOS is set to Polish, otherwise in English.
UI_LANG=$(defaults read -g AppleLanguages 2>/dev/null | tr -d ' "(),\n' | cut -c1-2)
msg() { if [ "$UI_LANG" = "pl" ]; then echo "$1"; else echo "$2"; fi; }

fail() {
    echo
    grep -i "error" "$LOG" | tail -n 20
    echo
    msg "$1" "$2"
    msg "Pelny opis jest w pliku $LOG." "The full log is in $LOG."
    rm -rf "$TMP"
    exit 1
}

if ! xcode-select -p >/dev/null 2>&1; then
    msg "Potrzebne sa narzedzia Apple (darmowe). Zaraz pojawi sie okno instalacji." \
        "Apple's Command Line Tools are needed (free). An installation window will open."
    msg "Po jej zakonczeniu uruchom ten skrypt jeszcze raz." \
        "When the installation is done, run this script again."
    xcode-select --install
    exit 1
fi

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
APP="XMajan.app"
ZIP="XMajan-$VERSION.zip"
LOG="build.log"
TMP=$(mktemp -d)
rm -rf "$APP" "$ZIP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
: > "$LOG"

msg "Kompiluje wersje $VERSION dla Apple silicon i Intela, to potrwa okolo dwoch minut..." \
    "Building version $VERSION for Apple silicon and Intel, this takes about two minutes..."
for ARCH in arm64 x86_64; do
    xcrun --sdk macosx swiftc -O -swift-version 5 \
        -target "$ARCH-apple-macosx11.0" \
        Sources/XMajan/*.swift \
        -o "$TMP/XMajan-$ARCH" >> "$LOG" 2>&1 \
        || fail "Kompilacja sie nie udala." "The build failed."
done
lipo -create "$TMP/XMajan-arm64" "$TMP/XMajan-x86_64" \
    -output "$APP/Contents/MacOS/XMajan" >> "$LOG" 2>&1 \
    || fail "Nie udalo sie polaczyc wersji dla obu procesorow." "Could not combine the builds for both processors."
rm -rf "$TMP"

cp Info.plist "$APP/Contents/Info.plist"
cp xmajan.icns "$APP/Contents/Resources/xmajan.icns"
cp -R Sources/XMajan/Resources/. "$APP/Contents/Resources/"
find "$APP" -name ".DS_Store" -delete
xattr -cr "$APP"
codesign --force --sign - "$APP" >> "$LOG" 2>&1 \
    || fail "Nie udalo sie podpisac aplikacji." "Could not sign the app."

ditto -c -k --keepParent "$APP" "$ZIP"
msg "Gotowe: $(pwd)/$ZIP" "Done: $(pwd)/$ZIP"
msg "Dodaj ten plik do nowego wydania w zakladce Releases na GitHubie." \
    "Attach this file to a new release under Releases on GitHub."
open -R "$ZIP"
