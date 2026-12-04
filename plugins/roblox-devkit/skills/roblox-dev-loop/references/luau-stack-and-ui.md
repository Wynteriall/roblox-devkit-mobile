# Luau Stack, Mobile UI & Release Stripping

## Pinned Core Toolchain (`rokit.toml`)

All 10 tools run natively on Linux (`~/.rokit/bin` via `scripts/setup-cloud-env.sh`): `rojo`, `lune`, `selene`, `stylua`, `luau-lsp`, `wally`, `wally-package-types`, `blink`, `darklua`, `asphalt`.

## Wally & Require Aliases

- Run `bash scripts/sync-packages.sh` whenever `wally.toml` changes.
- Use `.luaurc` aliases (`@shared/`, `@packages/`, `@serverpackages/`) or relative `./` / `../` paths.
- Keep `luau-lsp analyze` pinned to `--flag:LuauSolverV2=false`.

## Blink Networking (`0.18.9`)

- Edit `blink.blink` and regenerate committed Luau files with `blink blink.blink --yes`.
- `scripts/verify.sh` checks freshness automatically so generated files never drift from `blink.blink`.

## Mobile-First UI (`Vide 0.4.1` + `Charm` + `Theme.luau`)

- Pull colors, typography, radii, spacing, and touch dimensions from `src/shared/Devkit/Theme.luau`.
- Always set `ScreenInsets = Theme.Layout.SafeInsets` (`CoreUISafeInsets`) and `ZIndexBehavior = Enum.ZIndexBehavior.Sibling`.
- Keep all interactive buttons `>= 48x48` logical pixels (`Theme.Touch.MinTargetPx`) inside phone thumb zones; avoid hover-only affordances or keyboard-only shortcuts.
- Never nest `CanvasGroup`s.

## `__DEV_BUILD__` Release Stripping (`darklua.release.json`)

- Dev builds (`scripts/build-dev.sh` -> `dist/dev.rbxl`) leave `__DEV_BUILD__` undefined (`nil`), so `if __DEV_BUILD__ ~= false then` evaluates `true` on your phone inside your Private Test Place.
- Release builds (`scripts/build-release.sh` -> `dist/release.rbxl`) inject `__DEV_BUILD__ = false`, run `compute_expression` + `remove_unused_if_branch`, and verify `DevkitPerfHudGui` and `DevkitMobileToggle` are completely gone from `dist/src/`.
- Never write bare `if __DEV_BUILD__ then` (in dev builds `nil` is falsy!).
