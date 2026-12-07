# Design Checklist

## Tokens
- Name semantic tokens (surface, text, border, accent); record each value and its source file:line.
- Example: `--color-surface: #0b1020` (theme.css:12).
## Contrast
- Test text/background pairs against WCAG AA (4.5:1) and AAA (7:1); record the target and measured ratios.
- Example: body text #e6e6e6 on #0b1020 = 14.8:1 (AA/AAA).
## Typography
- Record font families, the type scale (sizes, weights, line heights) and where each is used.
- Example: display 32/1.2, body 16/1.5, caption 13/1.4.
## Spacing
- Record the spacing scale and its unit; note the base grid.
- Example: 4, 8, 12, 16, 24, 32, 48 px on a 4 px grid.
## Motion
- Record durations, easing and reduced-motion behavior.
- Example: 150 ms ease-out; respect prefers-reduced-motion.
## Components
- Inventory the component set and the library/provider in use.
- Example: Button, Input, Dialog, Tabs from the project UI library.
## States
- For each interactive component document default, hover, focus, active, disabled, loading and error states.
## Responsive
- Record breakpoints and layout changes at each size.
- Example: 640, 768, 1024, 1280 px; sidebar collapses below 768.
## Accessibility
- Check keyboard navigation, visible focus, ARIA roles/labels, touch target size and reduced motion.
## Decisions
- Log each decided item with the reason and the evidence or approval behind it.
## Open Questions
- List unresolved choices with the person who must decide and what happens if they are left open.

