# Design archive — 2026-11-30

Status: approved visual direction / concept exploration. Not a Codex implementation task. Current engineering work remains STAGE 1E.3B.2 ENGINE MIGRATION & ALL FIXES. Do not interrupt it, modify gameplay, or merge this design archive into main without coordination. ARROW FLOW is an internal working name only; final brand remains undecided.

## Approved image references

- `references/ui_light_approved.png` — latest approved clean, contemporary light UI direction; inspiration, not a pixel-perfect specification. Dark theme also planned. Preserve the real existing independent, orthogonal, bent arrow paths and dotted board; no square tiles, single snake, construction scenery, or decorative red arrows all around the track. Rush patrol is a moving red arrow, not the static perimeter. Numbers, prices, progress and texts in the concept are illustrative, not approved economy settings.
- `references/ui_icons_style.png` — approved general visual reference for reward and control icons, not an atlas ready to import. Ignore unplanned obstacles/features; the individual booster originals below take precedence over any variant in a sheet.
- Original booster PNGs, 1254×1254, RGBA, transparent background, no text: `boosters/hint.png`, `portal.png`, `eraser.png`, `extra_life.png`, `freeze.png`, `slow.png`, `shield.png`, `reverse.png`, `ghost.png`, `pulse.png` (all under boosters/). Portal replaces the magic wand; do not use the wand. Keep these exact originals for later optimization/import. The modern UI should be restrained; glossy icons provide accents rather than turning the whole UI into a cartoon arcade.

**Archive status:** PNG originals and references are packaged in ARROW_FLOW_DESIGN_ARCHIVE_2026-11-30.zip, not yet uploaded to GitHub. Paths in this README describe the intended structure.

## Agreed product direction

First release: RuStore, Russian default, full English and Simplified Chinese localization. Translation keys, font coverage, saved language, responsive layouts. Two playable modes: Classic and Rush, target 100 levels each. Two visible locked Coming Soon cards: Time Attack (timed clearance) and Catch (catch arrows with a moving character; a miss costs a life and the arrow disappears, blocked arrows stay). No implementation of those two modes before first release; no promised dates. Preserve existing Classic/Rush rules and saves; longer patrols as difficulty increases. Theme choices light/dark/system.

Splash: RomiQo Lab and eventual brand, subtle arrow animation without artificial delay. Home: balance, settings, mode cards, shop, rewarded video +100 coins (proposed), reward/sticker collection. Gameplay: actual bent arrows, lives, level, balance, booster counts, accessible controls, pinch zoom/pan/reset without accidental moves. Victory: fanfare, confetti, reward animation, next level; honor sound/vibration settings. No forced ads during play or tutorial.

Common boosters: hint highlights safe arrow temporarily (5 s proposed); portal automatically launches one safe arrow; eraser lets player select any arrow; extra life after defeat. Rush-specific: freeze, slow, shield, reverse, ghost, pulse. Durations, prices, unlock levels and reward economy provisional; no mandatory boosters for solvability. Inventory shop, optional rewarded video when empty (one selected booster), confirmed ad completion only, no double rewards; pause Rush during ads. Interstitials between levels only, proposed cadence to balance later; paid coin packs and removal of forced ads planned. Existing confirmed economy preserved until separate balancing task.

Collectible sticker/achievement concept: fast clear, perfect clear, win streak 3/5/10, consecutive daily logins (Duolingo-style counter), morning/day/evening/night play, milestones 3/7/30/100 days and longer streaks; first Rush win. Design exploration only: thresholds and day/timezone rules need agreement, distinguish actual wins from arrow-removal combos; no arrow combos. Win-streak coin multiplier deferred. Daily rewards and achievements must not block first release unless explicitly approved; explore collection visuals now. No automatic monetary reward implied by sticker.

## Integration notes

Keep design files separate from runtime assets and APK. Before actual implementation, finish and accept current engineering work. Later define responsive Godot design system, original UI assets, separate UI stages and tests. Do not reproduce competitor branding/art. Rejected references: construction-themed cartoon UI, neon tile/snake UI, magic wand. Current archive does not authorize changing package ID, gameplay, SDK, monetization, or release scope.
