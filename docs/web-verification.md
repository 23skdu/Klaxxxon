# Manual Web / input verification checklist

Automated gates cover logic, determinism, reachability and exported artifacts. The following
checks require a human at a browser or gamepad and are **not** faked by `make check`.

## Build and serve

1. `make build-web` (COOP/COEP service worker is checksum-pinned).
2. `make serve-web`, then open `http://127.0.0.1:8080`.
3. Confirm the title art and prompt appear on the first drawn frame (no boot splash).
4. Confirm the browser console has no script errors. Nonfatal importer messages about
   `split.size()` are expected in the Godot editor only.

## Audio unlock

- [ ] Music is silent before the first interaction (browser policy).
- [ ] The first key press, mouse click or gamepad button starts the level score.
- [ ] Music changes when the space zone hands off to `level_02`.
- [ ] Fire, hit, explosion and wave-clear cues are audible after unlock.
- [ ] Captions (when enabled in Settings) show the same events.

## Keyboard

- [ ] Arrows **and** WASD move in the trench; `E` thrusts, `Q` brakes.
- [ ] `Space` / `J` fires with the shared cooldown; `K` drops a bomb; `M` drops a mine.
- [ ] `Esc` returns to the menu; `P` pauses and resumes.
- [ ] On GAME OVER / VICTORY, `Enter` or `R` restarts.
- [ ] `S` opens Settings; `U` opens SpacePort from the menu.

## Gamepad

- [ ] Left stick / D-pad moves; right shoulder thrusts, left shoulder brakes.
- [ ] Button A fires, B drops a bomb, Y returns to menu.
- [ ] Start pauses/resumes; X opens SpacePort from the menu.
- [ ] Button A restarts on the result overlay.

## Accessibility

- [ ] Settings persists colorblind palette, reduced motion, captions, UI scale, assist speed and
      control preset across a reload.
- [ ] `CONTROLS` cycles standard / left-handed / right-handed presets and applies immediately.
- [ ] Reduced motion removes camera easing, parallax stars/dust and menu prompt pulsing.
- [ ] Enemy and pickup identity is still readable with color ignored (shape coding + altitude text).

## Sign-off

Record the browser, OS and gamepad model here when the checklist passes, then tick the final
Phase 6V roadmap box. Until then 6V remains "in progress (manual Web check pending)".
