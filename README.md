# Hearthvein

A cozy-with-stress top-down space mining game. Mine asteroids by balancing laser power against distance, strip derelict wrecks, smelt ore at Emberdeep, and work guild contracts for standing, liveries and specialist upgrades.

Built with Godot 4.8 (Compatibility renderer so it runs in browsers; glow is drawn as soft additive halos in `scripts/glow_draw.gd`). Portrait, touch-first; mouse and keyboard work for testing.

## Play
In a browser, on phone or PC: https://nizfoo.github.io/hearthvein/

The site is served from the `gh-pages` branch, which holds the exported web build. To update it, export the "Web" preset to `build/web/` and commit that folder's contents to `gh-pages`.

## Run it locally
Open Godot, choose Import, select this folder's `project.godot`, then press F5.

## Controls
- Drag anywhere: fly (floating joystick)
- Tap a rock or wreck: lock on; tap again to release
- Power bar on the right edge: laser or scraper power. Zero power on a locked target scans it.
- Dock by easing nose-first into a station port under 35 speed.
- Keyboard: WASD to fly, Q and E for power.

## Layout
- `scripts/data.gd` (autoload `D`): every tunable number, material, upgrade, guild and colour.
- `scripts/save.gd` (autoload `S`): progress, saved to `user://hearthvein_save.json`.
- `scripts/main.gd`: simulation (flight, mining, salvage, docking, tow, smelting, contracts, input).
- `scripts/world_draw.gd`: world rendering. Matter is dark; only working things emit HDR light.
- `scripts/glow_draw.gd`: soft additive light halos (works on web).
- `scripts/fx.gd`: particles.
- `scripts/hud.gd`: flight HUD. `scripts/station_ui.gd`: docked screens.
- `shaders/grain.gdshader`: film grain.
- `tests/`: headless smoke test (`godot --headless --path . res://tests/test.tscn`).

Fonts: Chakra Petch and Saira Condensed, SIL Open Font License (see `fonts/`).
