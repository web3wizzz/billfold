# Billfold Typography

## Fonts (all free, Google Fonts)
| Use | Font | Why |
|---|---|---|
| Headings, balance, brand | **Plus Jakarta Sans** (600, 700, 800) | Friendly, modern, confident |
| Body and UI | **Inter** (400, 500, 600) | Highly legible at small sizes |
| Addresses, tx hashes, amounts in receipts | **JetBrains Mono** (400, 500) | Clear characters, no 0/O confusion |

Fallback stack: `system-ui, -apple-system, "Segoe UI", Roboto, sans-serif`

```html
<link href="https://fonts.googleapis.com/css2?family=Inter:wght@400;500;600&family=JetBrains+Mono:wght@400;500&family=Plus+Jakarta+Sans:wght@600;700;800&display=swap" rel="stylesheet">
```

```js
// tailwind.config.js
fontFamily: {
  display: ['"Plus Jakarta Sans"', 'system-ui', 'sans-serif'],
  sans: ['Inter', 'system-ui', 'sans-serif'],
  mono: ['"JetBrains Mono"', 'ui-monospace', 'monospace'],
}
```

## Type scale (mobile first)
| Token | Size / line height | Weight | Use |
|---|---|---|---|
| display | 40 / 44 | 800 | Main balance |
| h1 | 28 / 34 | 700 | Screen titles |
| h2 | 22 / 28 | 700 | Section titles |
| h3 | 18 / 24 | 600 | Card titles |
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
