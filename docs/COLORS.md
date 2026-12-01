# Billfold Color System (v3: Violet Dusk + Peach)

**Direction:** deep indigo to violet gradients with a warm peach accent on soft lavender-white surfaces. Modern, friendly, and distinctive: a wallet people enjoy opening, not a crypto casino.

Coolors: https://coolors.co/1b1040-4b2bc0-6d3df5-8b5cf6-ff9e7a
UI neutrals: https://coolors.co/f8f6ff-ffffff-efe9ff-e6e0f8-150e33

## Core palette
| Role | Name | Hex |
|---|---|---|
| Deepest brand / dark surfaces | Midnight Indigo | `#1B1040` |
| Mid brand | Royal Indigo | `#4B2BC0` |
| **Primary button / links** | Violet | `#6D3DF5` (white text about 5.8:1, passes AA) |
| Primary hover | Deep Violet | `#5629D6` |
| Bright brand (gradient end) | Orchid | `#8B5CF6` |
| Primary soft background | Lilac Mist | `#EFE9FF` |
| Accent | Peach | `#FF9E7A` |
| Accent soft | Cream Peach | `#FFEFE8` |
| Accent deep (text on peach bg) | Burnt Peach | `#B5441F` |
| Ink | Ink | `#150E33` |
| Muted text | Dusk | `#6B6590` |
| Border | Line | `#E6E0F8` |
| Background | Lavender White | `#F8F6FF` |
| Surface | White | `#FFFFFF` |

## Gradients
| Name | Use | CSS |
|---|---|---|
| **Wallet** | Balance card, hero | `linear-gradient(135deg, #1B1040 0%, #4B2BC0 55%, #8B5CF6 100%)` |
| **Card** | Virtual card | `linear-gradient(145deg, #150C33 0%, #2E1C7A 60%, #5B3BDB 100%)` |
| **Peach sheen** | Badges, card chip, highlights | `linear-gradient(135deg, #FFC4A3 0%, #FF8E6B 100%)` |
| **Splash** | Onboarding background | `radial-gradient(120% 80% at 20% 0%, #4B2BC0 0%, #1B1040 60%)` |
| **Soft lilac** | Section headers, empty states | `linear-gradient(180deg, #EFE9FF 0%, #F8F6FF 100%)` |
| **Glow** | Success moment | `radial-gradient(circle, rgba(139,92,246,.35) 0%, rgba(139,92,246,0) 70%)` |

## Status
| Role | Hex | Soft bg |
|---|---|---|
| Success | `#1F9D55` | `#E6F6EC` |
| Warning | `#E8890C` | `#FDF0DB` |
| Error | `#E5484D` | `#FDECEC` |
| Info (pending) | `#2F6FED` | `#E8F0FE` |

## Dark mode
| Role | Hex |
|---|---|
| Background | `#0C0820` |
| Surface | `#150F33` |
| Surface raised | `#1E1648` |
| Border | `#2C2260` |
| Text | `#EFEBFF` |
| Muted text | `#A29BCF` |
| Primary | `#A78BFA` (text on it: `#0C0820`) |
| Accent | `#FFB08F` |

## CSS variables
```css
:root {
  --indigo: #1B1040; --royal: #4B2BC0; --orchid: #8B5CF6;
  --primary: #6D3DF5; --primary-hover: #5629D6; --primary-soft: #EFE9FF;
  --accent: #FF9E7A; --accent-deep: #B5441F; --accent-soft: #FFEFE8;
  --ink: #150E33; --muted: #6B6590; --border: #E6E0F8;
  --bg: #F8F6FF; --surface: #FFFFFF;
  --success: #1F9D55; --warning: #E8890C; --error: #E5484D; --info: #2F6FED;
  --grad-wallet: linear-gradient(135deg, #1B1040 0%, #4B2BC0 55%, #8B5CF6 100%);
  --grad-card: linear-gradient(145deg, #150C33 0%, #2E1C7A 60%, #5B3BDB 100%);
  --grad-accent: linear-gradient(135deg, #FFC4A3 0%, #FF8E6B 100%);
  --grad-splash: radial-gradient(120% 80% at 20% 0%, #4B2BC0 0%, #1B1040 60%);
  --grad-soft: linear-gradient(180deg, #EFE9FF 0%, #F8F6FF 100%);
}
@media (prefers-color-scheme: dark) {
  :root {
    --primary: #A78BFA; --primary-hover: #C4B0FC; --primary-soft: #1E1648;
    --accent: #FFB08F;
    --ink: #EFEBFF; --muted: #A29BCF; --border: #2C2260;
    --bg: #0C0820; --surface: #150F33;
    --grad-soft: linear-gradient(180deg, #1E1648 0%, #0C0820 100%);
  }
}
```

## Rules
- White text only on Violet buttons and on the Wallet, Card, and Splash gradients.
- Peach is for highlights only: upcoming-charge badge, card chip, success touches, logo dot. Never body text, never large areas.
- One hero gradient per screen.
- Theme color for the PWA: `#1B1040`.
- Logo: symbol in Violet `#6D3DF5`, dot in Peach `#FF9E7A`, wordmark in Midnight Indigo `#1B1040`.
