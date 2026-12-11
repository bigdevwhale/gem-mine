<div align="center">

<img src="docs/logo.png" width="96" alt="Gemstone Mine" />

# Gemstone Mine

### A story minesweeper: Lada goes down the mine to find the missing shift

[Website](https://bigdevwhale.github.io/stillcraft/apps/gemmine/) · [Download APK](https://github.com/bigdevwhale/gem-mine/releases/latest/download/GemMine.apk) · [Русский](README.ru.md) · [Changelog](CHANGELOG.md)

</div>

The last shift never came up. Lada, a prospector with a pickaxe and a red flag, rides the lift down twelve stations to bring them home. Every field is a 7×8 minesweeper board that can always be solved by logic, with no guessing.

No ads, no purchases, no internet.

<p align="center">
<img src="docs/screenshots/en/1-field.png" width="200" alt="A field on the Copper Line">
<img src="docs/screenshots/en/2-guardian.png" width="200" alt="Meeting a guardian">
<img src="docs/screenshots/en/3-station.png" width="200" alt="Station card with the supply shop">
<img src="docs/screenshots/en/4-daily.png" width="200" alt="The daily field">
</p>

## How it plays

- **Dig for veins, not just around mines.** Open a safe slab next to a turquoise vein, then tap the vein. Three gems start the lift, two more pay extra.
- **Twelve stations, 240 fields.** Each station has six jobs (scouting, rush delivery, marked orders, heavy freight, careful mining, special post) and a two-phase guardian fight at the end.
- **Guardians strike back.** Every few pick strikes a guardian drops rubble, grows moss over clues or freezes the board. A tap clears it, but whatever is still standing when the next strike lands costs a heart. The bounty starts at 200 and loses 25 for every strike the guardian gets in.
- **Six guardian trials.** Knock off armour plates, crack cocoons, play a melody, secure terminals, open a whole railed row, or beat a cave-in with a limited number of pick strikes.
- **Three acts, three rules.** Gold nuggets under copper rocks, spores that cover a clue every 8 strikes (clear them in time for +10, or they spread), slabs frozen in permafrost. Caves come in different shapes. From station six on, some deductions need two neighbouring clues read together, and the solver checks boards with that rule.
- **The brigade.** Each guardian you beat frees two miners; pick one. Six perks: a blaster who takes a blast, a geologist who lights a safe slab, a medic, a signalman and more.
- **Gambles and second chances.** A vein marked “?” can't be reached by logic and pays +60. One blast per field can be undone. Spend the safe on a lamp, a hard hat or a first aid kit at each station. A lamp lights the safe way to a “?” vein first.
- **The daily field.** One shared board a day with a streak counter.
- **The story.** A comic prologue, Lada's journal at every station, comics after the three main guardians and a finale with the whole shift.
- **English and Russian**, optional vibration and animations.

## Build

Godot 4.5.1 (GL Compatibility). Open `project.godot` in the editor, or run the checks headless:

```
godot --headless --path . --script res://tests/check.gd   # 120 seeds, three full 240-field runs, rules and saves
godot --headless --path . --script res://tests/touch.gd   # taps, layouts, pause and disk restore (uses a temp APPDATA)
```

Export with the Android preset in `export_presets.cfg`. Package id: `games.gemmine.expedition`.

Part of [StillCraft](https://bigdevwhale.github.io/stillcraft/), small free apps without ads.

## License

MIT. Font: Rubik Mono One (SIL OFL). Pictures were made with the help of a neural network; prompts are in `art/SOURCES.txt`.
