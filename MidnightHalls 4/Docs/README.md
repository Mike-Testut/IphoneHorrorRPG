# Midnight Halls – Scaffold

This is a minimal SpriteKit project scaffold for a spooky top‑down slasher/survivor RPG.
Drop these files into a new Xcode iOS SpriteKit project and replace existing files as needed.

## Where to put things
- **Content/DataPack/** → BLUE folder (Folder Reference) so it ships in the app bundle.
- **Assets.xcassets** → add imagesets (e.g., `school_tiles`) here.
- **Game/Scenes** → GameScene (overworld) and EncounterScene (turn-based).

## First run
1) Ensure all `.json` files have Target Membership checked.
2) Run on device/simulator — the map will render even without a tilesheet (blank tiles).