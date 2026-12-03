# Billfold Typography

## Fonts
| Use | Font | Weights |
|---|---|---|
| All UI and display | **Onest** | 400, 500 only |
| Addresses, amounts, hashes | **Geist Mono** | 400, 500 |

No weight above 500. Fallback: `system-ui, sans-serif`.

```html
<link href="https://fonts.googleapis.com/css2?family=Geist+Mono:wght@400;500&family=Onest:wght@400;500&display=swap" rel="stylesheet">
```

## Type scale (mobile first)
| Token | Size / line height | Weight | Use |
|---|---|---|---|
| display | 40 / 44 | 500 | Main balance |
| h1 | 28 / 34 | 500 | Screen titles |
| h2 | 22 / 28 | 500 | Section titles |
| h3 | 18 / 24 | 500 | Card titles |
| body | 16 / 24 | 400 | Default text |
| body-sm | 14 / 20 | 400 | Secondary text |
| caption | 12 / 16 | 500 | Labels, timestamps |
| mono | 13 / 18 | 500 | Addresses, hashes |

## Rules
- Body text never below 14px; inputs 16px to avoid iOS zoom.
- Amounts use tabular numbers: `font-variant-numeric: tabular-nums`.
- Truncate addresses as `0x1234...abcd` in mono with a copy button.
- Sentence case everywhere, no ALL CAPS except tiny labels with letter spacing.
- Max line length 65 characters for long text.
- Test the ₦ glyph in both fonts. If it falls back, use the next candidate.
