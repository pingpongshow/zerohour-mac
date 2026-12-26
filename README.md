<p align="center"><img src="assets/generalsx-zh_icon.png" alt="" width="128" height="128"></p>

# Zero Hour for Mac

A native, double-click Mac app for **Command & Conquer: Generals – Zero Hour**, built on
[GeneralsX](https://github.com/fbraz3/GeneralsX). It draws with Metal and needs no Windows, emulator or
Homebrew to play.

**You need your own copy of the game.** No game files are included or downloaded.

## Playing

1. Build the app (below) and open `Zero Hour.app`.
2. Choose the folder or zip with your Generals and Zero Hour files. If they are separate, select both.
3. The app copies them once (about 2.3 GB) and starts the game. Your originals stay as they are.

Needs an Apple silicon Mac. The lowest macOS version is that of the libraries it was built with; with current
Homebrew libraries that is macOS 26.

Saves, options and your own maps are in `~/Library/Application Support/GeneralsX/GeneralsZH`.

## Building

```bash
brew install cmake ninja meson ccache glslang ffmpeg openssl@3 protobuf pkg-config
export VCPKG_ROOT=/path/to/vcpkg
./mac-app/build-engine.sh
./mac-app/build-app.sh
```

The result is `mac-app/build/Zero Hour.app`. Custom maps placed in `mac-app/maps/<Name>/<Name>.map` are packed in.

## What differs from GeneralsX

- `mac-app/`: the app, its first-launch window and the packaging scripts.
- A memory leak in the Metal driver is fixed: graphics buffers were never freed, so memory grew until the game froze.
- GeneralsX change [#544](https://github.com/fbraz3/GeneralsX/pull/544) is undone, because it left the ground black on Metal.

This repository starts from a snapshot of GeneralsX (release 1.5.2 plus four later fixes). The full history and
its authors are in the [GeneralsX repository](https://github.com/fbraz3/GeneralsX).

## Credits and licence

The game code was released by Electronic Arts, developed further by
[TheSuperHackers](https://github.com/TheSuperHackers/GeneralsGameCode) and brought to the Mac by
[GeneralsX](https://github.com/fbraz3/GeneralsX) and its contributors.

Licensed under GPL-3.0 with EA's additional terms; see [LICENSE.md](LICENSE.md). This project is not affiliated
with or endorsed by Electronic Arts. Command & Conquer is a trademark of Electronic Arts.
