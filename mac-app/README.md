# Zero Hour for Mac

A double-click app around GeneralsX. On first launch it asks for a folder or zip holding the player's own
Generals and Zero Hour files, copies them to `~/Library/Application Support/Zero Hour`, then starts the game.
It downloads nothing and contains no EA game files. Custom maps in `maps/` are packed into the app.

- `build-engine.sh` builds the game; `build-app.sh` packages it as `build/Zero Hour.app`.
- `Zero Hour --copy-from <folder or zip>...` copies without the window; `--check` tells whether the files are complete.
- Saves, options and maps: `~/Library/Application Support/GeneralsX/GeneralsZH`. Log: `~/Library/Logs/Zero Hour/game.log`.

GeneralsX change c9cc27ee7 (#544) is reverted here because it leaves the ground black on Metal. Check that
before taking in newer upstream versions.
