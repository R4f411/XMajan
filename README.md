<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="XMajan app icon">
</p>

<h1 align="center">XMajan</h1>

<p align="center">
  Classic mahjong solitaire for macOS, written in Swift.
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-11%2B-blue" alt="macOS 11 or later">
  <img src="https://img.shields.io/badge/Swift-5-orange" alt="Swift 5">
  <img src="https://img.shields.io/badge/license-MIT-green" alt="MIT license">
</p>

XMajan is a relaxing take on classic mahjong solitaire. Clear the board by matching pairs of free tiles. Every deal can be solved, and you can undo a move or ask for a hint at any time.

<p align="center">
  <img src="docs/game.png" width="760" alt="A game in progress">
</p>

<p align="center">
  <img src="docs/menu.png" width="760" alt="The main menu with six boards">
</p>

## Features

- **Six boards:** Pagoda, Snake, Owl, Temple, Beetle and Octopus, with 144 tiles each
- **Always solvable:** every deal has at least one solution
- **Unlimited undo and hints:** take back moves one at a time, or press H to see a pair you can remove (press it again for another pair)
- **Show matches:** hold the right mouse button on a tile to light up all matching tiles that aren't covered
- **Scoring with streak bonuses** and a timer that pauses when you switch to another app
- **Take a break:** go back to the main menu at any time and continue your game later
- **Statistics for each board:** games played and won, win rate, streaks and your top five scores
- **Five tile sets:** Classic, Large Symbols, Jade, Night and Sakura
- **Seven backgrounds:** Zen Garden, Koi Pond, Mountain Dawn, Bamboo, Wood, Lanterns and Sakura, with falling cherry blossom petals
- **Save and resume:** quit in the middle of a game and pick it up next time
- **Polish and English:** the game starts in your Mac's language, and you can switch at any time, even during a game
- Sound effects, animations, full keyboard control and full screen mode
- A native AppKit app with no third-party dependencies

## Requirements

macOS 11 Big Sur or later, on Apple silicon or Intel.

## Download

1. On the [latest release](https://github.com/R4f411/XMajan/releases/latest) page, download `XMajan-<version>.zip` from the **Assets** list and unzip it.
2. Drag **XMajan.app** to your Applications folder.
3. Open XMajan. The first time, macOS blocks it because the app isn't notarized by Apple:
    - **macOS 15 Sequoia or later:** click **Done**, open **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to the message about XMajan, then confirm.
    - **macOS 14 Sonoma or earlier:** Control-click the app, choose **Open**, then click **Open** again.

You only need to do this once. To update, download the new version and replace the app. Your settings, statistics and saved game are kept.

## Build from source

You need Xcode Command Line Tools, a free download from Apple. The build script offers to install them if they're missing. You don't need an Apple developer account.

1. Click the green **Code** button at the top of this page, choose **Download ZIP** and unzip the file.
2. Open Terminal, type `bash` and a space, drag `build.sh` from the unzipped folder onto the Terminal window and press Return.
3. After about a minute, the script creates `XMajan.app` in the same folder and opens it. You can move the app to your Applications folder.

Developers can also open `Package.swift` in Xcode and run the game from there. To make a release, run `release.sh`: it builds the app for both Apple silicon and Intel and packs it into a zip file you can attach to a GitHub release.

## How to play

Remove all 144 tiles by matching them in pairs.

A tile is **free** when no other tile lies on top of it and its left or right side is open. Click two free tiles with the same picture to remove them. If you run out of pairs, undo a few moves and try a different way.

Tiles must be identical, with two exceptions:

| Group | Tiles | Rule |
|---|---|---|
| Flowers | Plum, orchid, chrysanthemum, bamboo | Any flower matches any other flower |
| Seasons | Spring, summer, autumn, winter | Any season matches any other season |

Flower and season tiles have no numbers. A shared mark in the top left corner shows which group they belong to. In the picture below, the flowers are on the left and the seasons on the right.

![The four flower tiles and the four season tiles](docs/special-tiles.png)

### Scoring

- Each pair is worth 2 points.
- If the previous pair came from the same group (characters, bamboos, circles, winds, dragons, flowers or seasons), you get 2 bonus points. If it was the same tile, you get 4 instead. Within the flowers, and within the seasons, every tile counts as the same tile.
- From the third pair in a row from the same group, each pair earns 2 more points.
- Undoing a move takes back that pair's points and 1 more point.

## Controls

| Action | Shortcut |
|---|---|
| Select a tile | Click |
| Show matching tiles | Hold right-click, or Control-click and hold |
| Move between free tiles | Arrow keys |
| Select the highlighted tile | Space or Return |
| Deselect a tile | Esc |
| Main menu | Esc or ⌘L |
| New game | ⌘N or F2 |
| Restart the board | ⌘R |
| Undo | ⌘Z or Control-Z |
| Hint | H |
| Statistics | ⌘T or F4 |
| Options | ⌘, or F5 |
| Change appearance | ⇧⌘W or F7 |
| Help | ⌘? or F1 |

On most Mac keyboards, hold Fn to use the F keys.

The gear button in the bottom right corner of the main menu opens all settings in one window: tile set, background, language and game options. You'll find the same options in the menu bar.

## Project structure

```
XMajan/
├── Sources/XMajan/
│   ├── App.swift         App start, menus and game flow
│   ├── Model.swift       Rules, dealing and scoring
│   ├── BoardView.swift   Board drawing and animations
│   ├── Views.swift       Main menu, status bar and tips
│   ├── Dialogs.swift     Options, statistics, appearance and help windows
│   ├── Store.swift       Settings, statistics and saved games
│   ├── Language.swift    Polish and English texts
│   ├── Assets.swift      Loading images and sounds
│   └── Resources/        Artwork, sounds and board layouts
├── docs/                 Images for this page
├── build.sh              Build script
├── Info.plist            App bundle settings
├── Package.swift         Swift package, for Xcode
├── release.sh            Release build for Apple silicon and Intel
└── xmajan.icns           App icon
```

## License

XMajan is available under the [MIT License](LICENSE), which covers both the code and the artwork.

XMajan was created by [R4f411](https://github.com/R4f411).

All artwork, including the tiles, backgrounds and app icon, and all sound effects were created from scratch for this project. The Pagoda board uses the traditional mahjong solitaire layout. The other boards are original designs. The Chinese characters on the tiles were drawn with the free Noto Serif CJK font, and the numbers with DejaVu Sans.
