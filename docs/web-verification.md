# Web / input verification checklist

Automated gates cover logic, determinism, reachability and exported artifacts. The remaining
checks split into a machine-driven slice (`make verify-web`) and a human slice (browser audio,
gamepad, result-overlay restart) that is **not** faked by `make check`.

## Automated: `make verify-web`

`scripts/web_verify.mjs` serves `build/web` with the same COOP/COEP headers as `make serve-web`,
boots it in headless Chrome over the DevTools protocol, drives a real keyboard session, then
writes screenshots and `web-verify-report.json` to `/tmp/opencode/web-verify`.

Last run: 2026-11-26 — **9/9 checks, 0 console errors** (Chrome 158 headless, Ubuntu 26.04,
SwiftShader WebGL).

- [x] Title art and prompt appear on the first drawn frame (no boot splash): the canvas is live
  (1280x633) and consecutive frames differ, so the title screen animates.
- [x] The browser console has no script errors across boot, keyboard input, screen changes and
  reload. Nonfatal importer messages about `split.size()` are editor-only and do not appear.
- [x] Arrows **and** WASD move in the trench; `E` thrusts, `Q` brakes.
- [x] `Space` / `J` fires with the shared cooldown; `K` drops a bomb; `M` drops a mine.
- [x] `Esc` returns to the menu; `P` pauses and resumes (pause overlay captured).
- [x] `S` opens Settings; `U` opens SpacePort from the menu (`Esc` returns to the menu).
- [x] Settings persist across a reload: toggling captions changes the `settings.cfg` IndexedDB
  content, that content is still present after a reload, and toggling back round-trips the
  persisted bytes to the baseline.

Inspected screenshots: `01-title`, `02-after-enter`, `03-after-steer-fire`, `04-pause`,
`05-menu`, `06-settings`, `07-spaceport`.

## Build and serve (human pass)

1. `make build-web` (COOP/COEP service worker is checksum-pinned).
2. `make serve-web`, then open `http://127.0.0.1:8080`.
3. Confirm the title art and prompt appear on the first drawn frame (no boot splash).
4. Confirm the browser console has no script errors.

## Audio unlock (human only — headless Chrome is muted)

- [ ] Music is silent before the first interaction (browser policy).
- [ ] The first key press, mouse click or gamepad button starts the level score.
- [ ] Music changes when the space zone hands off to `level_02`.
- [ ] Fire, hit, explosion and wave-clear cues are audible after unlock.
- [ ] Captions (when enabled in Settings) show the same events.

## Keyboard (human confirmation)

- [ ] On GAME OVER / VICTORY, `Enter` or `R` restarts. (Needs a finished run; every other
  keyboard line above is machine-verified.)

## Gamepad (human only — no gamepad in headless Chrome)

- [ ] Left stick / D-pad moves; right shoulder thrusts, left shoulder brakes.
- [ ] Button A fires, B drops a bomb, Y returns to menu.
- [ ] Start pauses/resumes; X opens SpacePort from the menu.
- [ ] Button A restarts on the result overlay.

## Accessibility (human only — visual states)

- [ ] Settings persists colorblind palette, reduced motion, captions, UI scale, assist speed and
      control preset across a reload. (Captions persistence is machine-verified above.)
- [ ] `CONTROLS` cycles standard / left-handed / right-handed presets and applies immediately.
- [ ] Reduced motion removes camera easing, parallax stars/dust and menu prompt pulsing.
- [ ] Enemy and pickup identity is still readable with color ignored (shape coding + altitude text).

## Sign-off

Record the browser, OS and gamepad model here when the checklist passes, then tick the final
Phase 6V roadmap box. Until then 6V remains "in progress (manual Web check pending)".

Automated slice sign-off: headless Chrome 158 on Ubuntu 26.04, `make verify-web` 9/9 on
2026-11-26 against the `137264d` Web export, and `make verify-web --url
https://23skdu.github.io/Klaxxxon/` 9/9 against the deployed GitHub Pages artifact.
