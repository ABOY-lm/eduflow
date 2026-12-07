---
name: EduFlow
description: Local school dashboard with a monochrome, full-pill, Inter-led interface shared by web, Android and macOS.
colors:
  canvas: "#ffffff"
  surface-1: "#F6F6F6"
  surface-2: "#EEEEEE"
  ink: "#000000"
  ink-soft: "#1A1A1A"
  ink-muted: "#6B6B6B"
  ink-dim: "#9E9E9E"
  border: "#E2E2E2"
  border-soft: "#EEEEEE"
  border-strong: "#CFCFCF"
  accent: "#000000"
  accent-hover: "#1A1A1A"
  accent-ink: "#ffffff"
  accent-blue: "#2563EB"
  accent-violet: "#7C3AED"
  accent-teal: "#0E7490"
  accent-green: "#16A34A"
  accent-orange: "#EA580C"
  accent-red: "#DC2626"
  accent-pink: "#DB2777"
  status-amber: "#D97706"
  mark-light: "#FEF08A"
  dark-canvas: "#000000"
  dark-surface-1: "#161616"
  dark-surface-2: "#262626"
  dark-ink: "#FFFFFF"
  dark-ink-soft: "#EDEDED"
  dark-ink-muted: "#A3A3A3"
  dark-ink-dim: "#737373"
  dark-border: "#262626"
  dark-border-soft: "#1C1C1C"
  dark-border-strong: "#525252"
  dark-accent: "#ffffff"
  dark-accent-hover: "#D4D4D4"
  dark-accent-ink: "#000000"
  dark-card: "#101010"
typography:
  display:
    fontFamily: "Inter, -apple-system, BlinkMacSystemFont, 'Helvetica Neue', Helvetica, Arial, sans-serif"
    fontSize: "clamp(34px, 5vw, 52px)"
    fontWeight: 800
    lineHeight: 1.05
    letterSpacing: "-1.8px"
  headline:
    fontFamily: "Inter, -apple-system, BlinkMacSystemFont, 'Helvetica Neue', Helvetica, Arial, sans-serif"
    fontSize: "20px"
    fontWeight: 800
    lineHeight: 1.2
    letterSpacing: "-0.5px"
  title:
    fontFamily: "Inter, -apple-system, BlinkMacSystemFont, 'Helvetica Neue', Helvetica, Arial, sans-serif"
    fontSize: "17px"
    fontWeight: 800
    lineHeight: 1.3
    letterSpacing: "-0.3px"
  body:
    fontFamily: "Inter, -apple-system, BlinkMacSystemFont, 'Helvetica Neue', Helvetica, Arial, sans-serif"
    fontSize: "15px"
    fontWeight: 400
    lineHeight: 1.6
  label:
    fontFamily: "Inter, -apple-system, BlinkMacSystemFont, 'Helvetica Neue', Helvetica, Arial, sans-serif"
    fontSize: "12px"
    fontWeight: 700
    letterSpacing: "0.2px"
rounded:
  full: "9999px"
  auth-card: "24px"
  weather-card: "18px"
  card: "14px"
  control: "10px"
  checkbox: "6px"
spacing:
  container-padding: "24px"
  grid-gap: "14px"
  form-gap: "16px"
  control-padding: "12px 18px"
  card-padding: "20px 22px"
components:
  button-primary:
    backgroundColor: "{colors.accent}"
    textColor: "{colors.accent-ink}"
    rounded: "{rounded.full}"
    padding: "13px 22px"
  button-primary-hover:
    backgroundColor: "{colors.accent-hover}"
    textColor: "{colors.accent-ink}"
    rounded: "{rounded.full}"
    padding: "13px 22px"
  button-light:
    backgroundColor: "{colors.canvas}"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    padding: "13px 22px"
  input-pill:
    backgroundColor: "{colors.canvas}"
    textColor: "{colors.ink}"
    rounded: "{rounded.full}"
    padding: "12px 18px"
  card:
    backgroundColor: "{colors.canvas}"
    textColor: "{colors.ink}"
    rounded: "{rounded.card}"
    padding: "20px 22px"
---

# Design System: EduFlow

> Scope note: this file documents the **implemented** design. Every value below is
> cited to a source line or to a screenshot captured from the running Android
> app. Items without source evidence are explicitly labelled **Assumption** or
> listed under Decisions and Open Questions.

## Overview

**Creative North Star:** not yet confirmed by the project owner — see Decisions
and Open Questions. **Assumption (working label): "Monochrome Transit."** It
describes the incumbent system: a white canvas, black as the only default brand
color, content-width pill chrome, and motion used for state feedback rather
than decoration. The source comment names the reference directly: "Uber iOS
Designsprache: weiße Fläche, Schwarz als einzige Markenfarbe, Full-Pill-Geometrie
(9999px), Inter-Typografie" (`apps/web/src/app/uber.css:1-3`).

The palette is deliberately restrained: neutral greys carry hierarchy and black
is the action color. Eight optional accent colors exist as a *user choice*, not
as a second brand identity (`apps/web/src/app/uber.css:456-463`;
`android/.../ui/theme/Color.kt:42-51`). Dark mode inverts the pair — black
canvas, white accent — rather than introducing a new hue
(`apps/web/src/app/uber.css:439-453`).

Density is high but calm: 1px-bordered cards, compact 13px navigation pills and
large 30px numeric readouts coexist (`apps/web/src/app/uber.css:64,101,249`).
Android onboarding screenshots captured on the running emulator on 2026-11-29
show the same language translated to Compose: scattered grey dots on a near-white
canvas, 52dp full-width black pill buttons, white rounded cards with 1px borders,
circular radio controls and progress bars in the language picker.

**Key Characteristics:**

- Monochrome by default, eight opt-in accents (`apps/web/src/app/uber.css:456-463`).
- Full-pill geometry as the dominant control language (`apps/web/src/app/uber.css:20,85,108`).
- Inter on the web; system font on Android — see Typography.
- Near-flat cards, layered glass on floating chrome (confirmed by the project owner).
- Motion is short, state-driven and disabled under `prefers-reduced-motion`.

## Colors

Tokens are declared once in `:root` and overridden under `[data-theme="dark"]`.
Android mirrors them 1:1 (`android/.../ui/theme/Color.kt:5-28`).

### Primary

- **Absolute Black** / **Paper White** — **Assumption (name not confirmed; owner was
  still reviewing)**: `#000000` / `#ffffff`. Default accent and inverted accent ink
  in light mode (`apps/web/src/app/uber.css:9,16-18`). In dark mode the pair flips
  (`apps/web/src/app/uber.css:443,450-452`).

Optional user-selected accents (all evidence from `apps/web/src/app/uber.css:457-463`):
blue `#2563EB`, violet `#7C3AED`, teal `#0E7490`, green `#16A34A`, orange
`#EA580C`, red `#DC2626`, pink `#DB2777`. Each has a darker hover tone and white
accent ink. Black is the default via absence of `data-accent`
(`apps/web/public/theme.js:22-24,32-40`).

### Neutral

- **Canvas** `#ffffff` / dark `#000000` — page background (`uber.css:6,440`).
- **Surface 1** `#F6F6F6` / dark `#161616` — hover and raised neutral (`uber.css:7,441`).
- **Surface 2** `#EEEEEE` / dark `#262626` — active pills, soft tags (`uber.css:8,442`).
- **Ink** `#000000` / dark `#FFFFFF` — primary text (`uber.css:9,443`).
- **Ink Soft** `#1A1A1A` / dark `#EDEDED` — secondary text (`uber.css:10,444`).
- **Ink Muted** `#6B6B6B` / dark `#A3A3A3` — labels, meta, hints (`uber.css:11,445`).
- **Ink Dim** `#9E9E9E` / dark `#737373` — placeholders, footer, disabled hints (`uber.css:12,446`).
- **Border** `#E2E2E2` / dark `#262626`, **Border Soft** `#EEEEEE` / `#1C1C1C`,
  **Border Strong** `#CFCFCF` / `#525252` (`uber.css:13-15,447-449`).

Status colors: red `#DC2626`, amber `#D97706`, blue `#2563EB`, green `#16A34A`,
grey `#6B6B6B` for homework states and grade chips (`uber.css:343-353,373-377`);
Android mirrors them (`android/.../ui/theme/Color.kt:62-73`). Highlights use
`#FEF08A` in light and `#854D0E` with `#FEFCE8` ink in dark (`uber.css:146-147`).

**The One Voice Rule.** The default accent is black or white only. Color appears
through user choice or status semantics, never as a new brand hue — the eight
accents are options, not a palette to combine (`uber.css:456-463`).

### Contrast (WCAG 2.1, computed from declared token pairs)

Ratios are calculated from the hex values above; grades use AA 4.5:1 for normal
text, AA 3:1 for large text / UI components, AAA 7:1 for normal text.

| Pair | Ratio | Result |
|---|---:|---|
| Light ink `#000` on canvas `#fff` | 21.00:1 | AAA |
| Light accent-ink `#fff` on accent `#000` | 21.00:1 | AAA |
| Light ink-soft `#1A1A1A` on `#fff` | 17.40:1 | AAA |
| Light ink-muted `#6B6B6B` on `#fff` | 5.33:1 | AA |
| Light ink-muted on surface-1 `#F6F6F6` | 4.93:1 | AA |
| Light ink-dim `#9E9E9E` on `#fff` | 2.68:1 | **fails AA and 3:1** |
| Light border-strong `#CFCFCF` on `#fff` | 1.56:1 | non-text; below 3:1 UI target |
| Dark ink `#fff` on canvas `#000` | 21.00:1 | AAA |
| Dark ink on card `#101010` | 19.03:1 | AAA |
| Dark ink-muted `#A3A3A3` on `#000` | 8.33:1 | AAA |
| Dark ink-muted on surface-2 `#262626` | 6.00:1 | AA |
| Dark ink-dim `#737373` on `#000` | 4.43:1 | just below AA; AA-large only |
| Dark ink-dim on surface-2 `#262626` | 3.19:1 | AA-large only |
| White on status green `#16A34A` | 3.30:1 | AA-large only |
| White on status amber `#D97706` | 3.19:1 | AA-large only |
| White on status orange `#EA580C` | 3.56:1 | AA-large only |
| White on status blue `#2563EB` | 5.17:1 | AA |
| White on status red `#DC2626` | 4.83:1 | AA |
| Ink on highlight `#FEF08A` | 18.05:1 | AAA |
| Dark highlight `#FEFCE8` on `#854D0E` | 6.62:1 | AA |

Consequence: `#9E9E9E` must not be used for meaningful small text on white — it
is currently used for hints, placeholders and footers (`uber.css:12,109,292`),
which is a recorded accessibility gap, not a recommendation. White text on
green/amber/orange grade chips (`uber.css:371-377`) clears only the 3:1 large-text
threshold; the 16px chip numerals there are borderline and are listed as an open
question.

## Typography

**Display / Body font:** Inter (`uber.css:19,23`), loaded for weights 400, 500,
600, 700 and 800 (`apps/web/src/app/layout.tsx:25-27`). Fallback chain:
`-apple-system`, `BlinkMacSystemFont`, `Helvetica Neue`, Helvetica, Arial,
sans-serif (`uber.css:19`). **Android:** system font is used; the bundled
`inter.ttf` is deliberately unused (`android/.../ui/theme/Type.kt:9-10,17`). This
is a platform difference, not drift.

**Mono font:** `ui-monospace, SFMono-Regular, Menlo, Consolas, monospace` for
session IDs and API tokens (`uber.css:671,709`).

### Hierarchy

- **Display** — 800, `clamp(34px, 5vw, 52px)`, line-height 1.05, letter-spacing
  `-1.8px` for page titles (`uber.css:97`); auth hero is larger at
  `clamp(42px, 6vw, 58px)`, `-2px`, line-height 1 (`uber.css:272`).
- **Headline** — 800, 20px, `-0.5px` (`uber.css:390`); Android `headlineSmall`
  20sp / Bold (`Type.kt:37`).
- **Title** — 800, 17px, `-0.3px` for message/homework headings (`uber.css:148`);
  Android `titleMedium` 17sp / SemiBold (`Type.kt:39`).
- **Body** — 400, 15px, line-height 1.6 (`uber.css:145`); Android `bodyMedium`
  15sp (`Type.kt:42`).
- **Label** — 700, 12px, `0.2px` tracking for field labels (`uber.css:106`);
  uppercase eyebrows add `1.4px` tracking (`uber.css:96`); Android
  `SectionLabel` 11sp / Bold / `1.2sp` (`android/.../ui/common/RedesignUi.kt:242-246`).

Android's full scale runs from `displayLarge` 52sp / ExtraBold / `-0.035em` down
to `labelSmall` 11sp / Bold (`Type.kt:31-46`). The negative tracking matches the
web headlines.

## Layout

- Standard container: `max-width:1000px`, `padding:0 24px` (`uber.css:26`);
  wide container `max-width:1280px` (`uber.css:295`).
- Two-column desktop grid: `300px minmax(0,1fr)`, gap `24px` (`uber.css:296`);
  mail layout uses `minmax(300px,370px)` for the list pane (`uber.css:191`).
- Card padding `20px 22px` (`uber.css:101`); control/filter padding `18px`, gap
  `14px` (`uber.css:105`); form rhythm `16px` (`uber.css:578`).
- Stat grid: four columns, `14px` gap, collapsing to two columns at 720px
  (`uber.css:247,515`).
- **Breakpoints** (exact): 1200px mail pane narrowing (`uber.css:235`), 1100px
  week grid becomes horizontally scrollable (`uber.css:409`), 900px both
  two-column layouts collapse and mail detail becomes a fixed overlay
  (`uber.css:238,337,802`; `compat.css:155`), 760px auth layout stacks and
  short-height variant (`uber.css:287-288`), 720px nav/stat/overview/sessions
  compacting (`uber.css:497,512,673,711,805`; `compat.css:156`), 600px container
  padding drops to 14px and several rows wrap (`compat.css:157`).
- Mobile container padding is 14px below 600px (`compat.css:157`).

## Elevation & Depth

Confirmed philosophy: **layered glass, flat cards**. Cards are near-flat — a 1px
border plus a very subtle hover tint (`uber.css:101-102`) — while floating chrome
uses translucency and noticeably deeper shadows.

- **Nav pill**: `0 12px 40px rgba(0,0,0,.14)` with inset white highlights and
  `backdrop-filter:blur(24px) saturate(1.8)` (`uber.css:29`).
- **Search field**: `0 4px 16px rgba(0,0,0,.07)` (`uber.css:311`).
- **Menus and pickers**: `0 12px 32px rgba(0,0,0,.12)` / `0 12px 40px rgba(0,0,0,.14)`
  (`uber.css:207,524,593`).
- **Calendar**: `0 16px 44px rgba(0,0,0,.16)` (`uber.css:605`).
- **Auth card**: `0 18px 55px rgba(0,0,0,.09)` (`uber.css:274`).
- **Weather modal**: `0 24px 80px rgba(0,0,0,.3)` over `rgba(0,0,0,.45)`
  (`uber.css:742-744`).
- Dark mode deepens shadows and reduces highlights (`uber.css:78,533,606`).

**The Flat-By-Default Rule.** Do not add shadows to ordinary content cards;
depth belongs to overlays, sticky chrome and state lift (`uber.css:29,101,207,744`).

## Shapes

- `--r-full:9999px` drives buttons, pills, tags, inputs, toggle tracks and
  filter chips (`uber.css:20,64,85,108,134,414`; `RedesignUi.kt:290,323,352,378`).
- Cards and controls: 14px (`uber.css:101,105,248,524`); 12px for nested
  rows/replies (`uber.css:184-186`); 10px for grade chips and timetable cells
  (`uber.css:371,399`); 6px checkboxes (`uber.css:120`).
- Larger surfaces: 18px weather card/modal (`uber.css:721,744`), 24px auth card
  (`uber.css:274`), 16px calendar (`uber.css:605`).
- Android mirrors: `EduCard` 16dp with a 1dp border (`RedesignUi.kt:263-269`),
  primary buttons and search pills `CircleShape` (`RedesignUi.kt:290,378`).

**The Pill Rule.** If a control is clickable and narrower than a card, prefer the
full-pill radius over a small rounded rectangle (`uber.css:20,85`).

## Components

### Buttons

- **Shape:** full pill (`9999px`, `uber.css:85`; `RedesignUi.kt:378`).
- **Primary:** accent background, accent-ink text, `padding:13px 22px`, 700 /
  14px (`uber.css:85,87`); Android primary is 52dp tall, full width, 16sp
  SemiBold (`RedesignUi.kt:366-388`).
- **Hover / Active:** background shifts to accent-hover and the button lifts
  `translateY(-1px)` over `.12s`/`.15s` (`uber.css:85-88`).
- **Light / Secondary:** white fill, `1px solid --border-strong`, hover to
  surface-1 (`uber.css:90-91`).
- **Disabled:** Android uses `surfaceVariant` container and `onSurfaceVariant`
  content (`RedesignUi.kt:382-383`); the emulator's server-setup screen shows
  this as a light-grey pill with muted text.

### Inputs and fields

- **Pill input:** white on light, `#101010` on dark, `1px solid --border-strong`,
  `padding:12px 18px`, 14px / 600, focus changes the border to the accent
  (`uber.css:108-110,487`); search inputs override focus to a softer border and
  shadow (`uber.css:314`).
- **Custom select trigger:** same pill, chevron built from a rotated CSS border
  (`uber.css:583-590`); menu is a 14px card with 10px option rows
  (`uber.css:593-600`).
- **Checkbox:** custom 20px box, 6px radius, 1.5px border; checked uses the
  accent with a clip-path tick; focus-visible gets a 2px accent ring
  (`uber.css:120-125`). The native input is kept for keyboard and screen readers
  (`uber.css:118-119`).
- **Radio cards:** 12px body, 2px ink border and surface-1 background when
  checked (`uber.css:541-544`); Android uses circular radio rows in the language
  picker screenshot.

### Cards and containers

- **Corner / background:** 14px, white on light, `#101010` on dark, 1px border
  (`uber.css:101,481-485`).
- **Shadow:** none at rest; hover only tints the surface (`uber.css:102`).
- **Padding:** `20px 22px` (`uber.css:101`).

### Navigation

- Centered, content-width sticky pill with blurred translucent background
  (`uber.css:29-30`); links are 13px / 600 pills, active link uses
  `color-mix(in srgb, var(--accent) 10%, var(--canvas))` (`uber.css:64-66`).
- Scroll compacts the bar to primary links via `theme.js`
  (`apps/web/public/theme.js:86-101`), transitions are disabled under reduced
  motion (`uber.css:80-82`).
- Android uses a bottom bar rather than the pill nav (AGENTS.md describes it as
  the established navigation foundation; the emulator was not advanced far
  enough to capture the signed-in bottom bar).

### Tags, chips and status

- Tags are 11px / 700 pills with solid, soft, outline and muted variants
  (`uber.css:134-144`); grade chips are 10px-radius 46px-min-width blocks with
  white numerals (`uber.css:370-377`).
- Homework cards use a 6px left status border (`uber.css:348-352`); cancelled
  items drop to 60% opacity with a struck-through title (`uber.css:402-403`).

### Motion and interaction states

- Micro transitions: `transform .12s`, `background .15s` on buttons
  (`uber.css:85`); nav `.2s`/`.22s` (`uber.css:29-31`); checkbox `.12s`/`.15s`
  (`uber.css:120-125`).
- Entrance: `rise-in .55s cubic-bezier(.22,.8,.32,1.12)` with staggered
  `--d` delay (`uber.css:501-507`).
- Theme toggle thumb: `.42s cubic-bezier(.2,.8,.2,1)` (`uber.css:417`).
- Ambient auth animation: particle drift 70s, logo float 5s, electron orbit 18s
  (`uber.css:258,264-269,284-286`); live "now" dot pulses every 2s
  (`uber.css:792-793`).
- Reduced motion is honoured in four places (`uber.css:80-82,289,508-510,794`).

## Do's and Don'ts

### Do:

- **Do** use the declared tokens rather than new hex values; web and Android
  already share them (`uber.css:5-20`; `Color.kt:5-51`).
- **Do** use the full-pill radius for actions, filters and inputs (`uber.css:85,108`).
- **Do** preserve the visible focus rings: 2px outlines on nav scroll, checkbox,
  toggle, radio cards, picker and calendar controls (`uber.css:53,124,416,544,587,611`).
- **Do** keep native semantics: `role="alert"` for errors (`ui.tsx:19`),
  `aria-live` for session updates (`sessions-view.tsx:79`), `aria-expanded` /
  `aria-checked` / `aria-selected` on custom menus (`date-field.tsx:116-159`,
  `language-select.tsx:69-99`, `section-controls.tsx:89-100`).
- **Do** keep `prefers-reduced-motion` handling when adding animation
  (`uber.css:80,289,508,794`).

### Don't:

- **Don't** use `#9E9E9E` (ink-dim) for meaningful small text on white: 2.68:1
  fails WCAG AA (`uber.css:12,109,292`).
- **Don't** put white 16px numerals on green/amber/orange chips without checking
  contrast: those pairs are 3.19–3.56:1, AA-large only (`uber.css:371-377`).
- **Don't** add shadows to ordinary cards; the system is flat-by-default
  (`uber.css:101-102`).
- **Don't** use the eight optional accents simultaneously as a palette; they are
  user choices (`uber.css:456-463`).
- **Don't** introduce a second font on Android: the system font is intentional
  (`Type.kt:9-10`).

### Accessibility checks for reviewers

1. Run an automated contrast scan on both themes; confirm no *meaningful* text
   below 4.5:1 (known exceptions listed above).
2. Tab through each changed screen: every interactive element must show the
   established 2px focus ring and be reachable by keyboard.
3. Verify custom pickers, menus and date fields expose the same ARIA state
   attributes as their existing counterparts.
4. Toggle `prefers-reduced-motion` and confirm animations stop.
5. Check at 1200 / 900 / 720 / 600px that no horizontal overflow appears outside
   the intentionally scrollable nav, timetable and week grid.

## Decisions and Open Questions

**Decisions (with evidence)**

- Web design authority is `apps/web/src/app/uber.css`, with React adapters in
  `compat.css` (AGENTS.md; `compat.css:1-2`). No Tailwind config or CSS-in-JS
  theme exists in `apps/web`; there is no Tailwind dependency in
  `apps/web/package.json`.
- Theme selection is runtime: explicit `light`/`dark` from localStorage,
  otherwise follow the system (`theme.js:1-19,51-73`; `layout.tsx:29-33`).
- Accent selection is runtime and persisted; black means "no attribute"
  (`theme.js:22-50`).
- Android palette is a 1:1 port of the web tokens (`Color.kt:5`), and Android
  onboarding screenshots confirm the pill/dot/card language in practice.
- Elevation philosophy ("layered glass, flat cards") was confirmed by the
  project owner on 2026-11-29.

**Open questions**

1. **Creative North Star** — the owner asked to inspect the running Android
   emulator first; four onboarding screens were captured, but no final metaphor
   was confirmed. Working label "Monochrome Transit" is an assumption.
2. **Color character names** — owner answered "still looking"; the descriptive
   name "Absolute Black / Paper White" for `#000000`/`#ffffff` is an assumption,
   not a decision. Hex values are normative regardless of naming.
3. **Accessibility acceptance** — should the borderline 16px grade-chip
   numerals and light-mode ink-dim hints be corrected, or accepted as existing
   debt? No decision yet.
4. **Scope of this document** — the owner did not ask for the Impeccable
   `.impeccable/design.json` sidecar. It was not generated because its tonal
   ramps and shadow/motion snippets would require values not present in the
   source code (guessing).
5. **macOS tokens** were not inspected in this pass; AGENTS.md states macOS
   follows the web design, but that is a documented rule, not verified here.
