# @billfold/design

Shared look for the Billfold wallet and the future landing page. Change a token, icon, or primitive here. Do not copy the styles into an app.

## Import

```ts
import { Button, Icon, SegmentedControl } from "@billfold/design";
```

```css
@import "@billfold/design/tokens.css";
@import "@billfold/design/fonts.css";
@import "@billfold/design/theme.css";
```

Fonts are Onest 400 and 500, and Geist Mono. No weight above 500. Icons are Hugeicons stroke, rounded, and only `icons.tsx` may import the icon package.

## Rules

- This package imports nothing from the wallet app or the landing page.
- No viem, no Circle SDK, no router, no API calls.
- Buttons and inputs are 12px, cards 20px, sheets 24px.
- Motion is 150 to 300 ms, and reduced motion is respected.
- Peach is a highlight, not body text.

## Using this in the landing project

When `landing/` is added as a workspace, it imports the same files:

```css
@import "@billfold/design/tokens.css";
@import "@billfold/design/fonts.css";
@import "@billfold/design/theme.css";
```

```ts
import { Button, Badge, LogoMark } from "@billfold/design";
```

The landing page may use a larger display size and more space. It must not redefine colors, fonts, icons, or these primitives. One decorative hero background is allowed. Screenshots of the app stay the preview, so the two stay matched.

## Where this lives

This folder is `@billfold/design`. A future `app/` and `landing/` workspace should import it. Do not copy the tokens into those projects.

The live preview app is not an npm workspace yet. Moving it under `app/` would stop its dev server, which starts `npm run dev` at the repository root of that preview. Until workspaces are safe, that app vendors the same files at `src/design`.

