# From the Ranks: Ashes of the Pale (3D)

A Malazan fan RPG told by ordinary soldiers, for Windows PC. All of Book One, the prologue and seven chapters from Pale to Darujhistan, walked in 3D, with the squad's checks rolled on a d20 and its fights played turn by turn on the grid. The story runs on the original game's own code, so choices, saves and endings match it.

To play, unzip `FromTheRanks-windows.zip` and run `FromTheRanks.exe`. The game checks for a new version when it starts and updates itself.

Built with Godot 4.7. To work on it, open this folder in the Godot editor. Headless self-test: `godot --headless --path . -s res://scripts/js/play_js.gd -- 6000 7` plays Book One through; add a chapter number to start there. The story code in `data/js` is compiled from the original game's source by `tools/jsbuild/build.sh`.

See CREDITS.md. Unofficial fan work, not for sale.
