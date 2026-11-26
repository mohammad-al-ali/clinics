# Glass design system

A reusable visual system: frosted-glass surfaces over a soft coloured
background, one brand colour that an app can change at run time, and matching
light and dark themes. It is not tied to the clinic product. `clinic.html`
shows it applied to the clinic screens.

Status: web reference built on 2026-11-26 and checked in a desktop browser in
both themes. The Flutter package is not built yet. Not checked on a real phone.

## Files

| File | Purpose |
| --- | --- |
| `tokens.css` | Every colour, radius, spacing, and motion value. The only file an app themes. |
| `components.css` | Components, class prefix `g-`. Needs `tokens.css`. |
| `theme.js` | Optional. Switches theme and brand hue at run time and remembers the choice. |
| `index.html` | Generic showcase of every component, with a theme switch and colour picker. |
| `clinic.html` | The system applied to the clinic app: phone and desktop screens. |

Preview: start the `design-system` entry in `.claude/launch.json`, or run
`python -m http.server 8766 --directory design-system` and open
`http://localhost:8766/`.

## Use it in another app

1. Copy `tokens.css` and `components.css` (and `theme.js` for run-time switching).
2. Put `class="g-app"` on the page body or the app root.
3. Set the brand in one place:

```css
:root { --brand-h: 250; }  /* 188 teal (default), 250 blue, 295 violet, 150 green */
```

4. Choose the theme with `data-theme="light"` or `data-theme="dark"` on `<html>`.

Every colour in both themes is computed from three hues, so a new brand colour
never needs a second palette:

| Token | Default | Meaning |
| --- | --- | --- |
| `--brand-h` | 188 | Brand hue (OKLCH degrees) |
| `--brand-c` | 0.105 | Brand colourfulness |
| `--warm-h` | 55 | Warm counter-light in the light background |
| `--night-h` | 258 | Hue of the dark base |

The typeface is **Amiri** (owner, 2026-11-26), a classic Naskh with weights 400
and 700 only. It draws small for its point size, so body text is 17 px and the
smallest label 13.5 px. `--font` sets text; `--font-display` sets titles and
defaults to `--font`.

## Rules that keep it consistent

- One `g-hero` and one filled `g-btn` per screen, for the single most important thing. Everything else is glass.
- Status is always an icon, a word, and a colour together (`g-tag`).
- Glass needs something behind it. Use `g-app` (or the `--bg-image` token) as the backdrop; do not place glass on a flat colour.
- Touch targets are at least 44 px (`--tap`).
- Use logical properties (`inline-start`, `inline-end`) so RTL and LTR both work. Phone numbers, times, and tooth codes use `g-num` and stay left-to-right.
- Text sits on `--glass` or `--glass-strong`, never directly on the busy part of the backdrop.

## Components

Surfaces: `g-glass`, `g-glass--strong`, `g-sunken`, `g-hero`.
Actions: `g-btn` (`--glass`, `--ghost`, `--on-hero`, `--sm`, `--block`), `g-iconbtn`.
Choice and input: `g-chip`, `g-seg`, `g-field`, `g-switch`.
Lists: `g-list`, `g-row`, `g-avatar`, `g-time`, `g-tag` (`--ok`, `--warn`, `--danger`, `--brand`).
Numbers: `g-stat`, `g-ring`.
Navigation: `g-nav` (phone), `g-rail` (wide screens).
Type: `g-display`, `g-title`, `g-h2`, `g-body`, `g-cap`.

## Known limits

- Colours use CSS `oklch()` and `color-mix()`, which need a browser from 2023 or later.
- `backdrop-filter` blur is costly. In Flutter (CanvasKit) use real blur only on a few fixed surfaces (navigation, sheets) and translucent fills elsewhere; measure on a low-end phone before adopting it everywhere.
- Amiri is loaded from Google Fonts in these pages. An app that must work offline has to bundle the font files.
- The tooth artwork is an original SVG drawing. The tooth chart in `clinic.html` is a 2D placeholder for the interactive 3D model the owner asked for.
- White text on the light-theme brand gradient reaches about 4.3:1 at its lightest point, so keep that text 16 px bold or larger.
