# Billfold Logo Guide

## Concept
A **folded wallet / billfold** shape built from a rounded rectangle with a diagonal fold and a small peach "clasp" dot. Simple enough to read at 16px (favicon) and as an app icon.

## Elements
- **Symbol:** rounded-square wallet silhouette with a fold line, forming a subtle "B" in negative space (optional).
- **Accent:** one peach dot (the clasp or a coin edge).
- **Wordmark:** "billfold" in lowercase, Plus Jakarta Sans ExtraBold, tight letter spacing.

## Colors (from COLORS.md, Violet Dusk + Peach)
- Symbol: Violet `#6D3DF5`
- Accent dot: Peach `#FF9E7A`
- Wordmark: Midnight Indigo `#1B1040` (light bg) or White (dark bg)

## Variants needed
1. Full logo (symbol + wordmark), horizontal
2. Symbol only (favicon, in-app mark)
3. Monochrome (all white, all Midnight Indigo)
4. App icon: white symbol with peach dot on a Midnight Indigo `#1B1040` to Royal Indigo `#4B2BC0` gradient rounded square, 1024x1024
5. Favicon 32x32 and PWA icons 192x192, 512x512 (with maskable safe area)

## Rules
- Flat vector style for the symbol: no 3D, no shadows, no gradients inside the symbol itself (the app icon background may use the gradient).
- No coins, bitcoin symbols, lightning bolts, or blockchain nodes.
- Must stay recognizable at 16x16.
- Clear space around the logo equal to the height of the peach dot x 2.
- Minimum size: 20px symbol, 80px full logo.

## AI generation prompts

**Main logo prompt**
> Minimal flat vector logo for a mobile wallet app called "Billfold". A rounded-square folded wallet icon in vivid violet (#6D3DF5) with a diagonal fold line and one small peach (#FF9E7A) circular clasp dot. Clean geometric shapes, friendly and trustworthy fintech style, like Google Wallet meets a leather billfold. Solid white background, centered, no text, no gradients, no shadows, no coins, no crypto symbols.

**Wordmark prompt**
> Wordmark logo "billfold" in lowercase, bold geometric sans-serif similar to Plus Jakarta Sans ExtraBold, deep indigo color (#1B1040), with a small peach (#FF9E7A) dot accent. Flat vector, white background, modern fintech brand.

**App icon prompt**
> iOS and Android app icon, 1024x1024, deep indigo (#1B1040) to royal indigo (#4B2BC0) gradient rounded square background, centered white folded wallet symbol with a small peach (#FF9E7A) dot, flat minimal vector symbol, no text, no shadow.

**Negative prompt (if supported)**
> 3D, glossy, neon, bitcoin, coins, blockchain nodes, lightning bolt, photorealistic, text clutter, rainbow colors

## After generating
Ask the AI for SVG output, or vectorize the best result (Figma or Illustrator trace), then export all variants above.
