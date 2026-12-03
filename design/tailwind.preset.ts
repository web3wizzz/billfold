/** Tailwind theme values sourced from tokens.css. No font weight above 500. */
export const billfoldPreset = {
  theme: {
    fontFamily: {
      display: ["Onest", "system-ui", "sans-serif"],
      sans: ["Onest", "system-ui", "sans-serif"],
      mono: ["Geist Mono", "ui-monospace", "monospace"],
    },
    fontWeight: {
      normal: "400",
      medium: "500",
      semibold: "500",
      bold: "500",
      extrabold: "500",
    },
    borderRadius: {
      button: "12px",
      input: "12px",
      card: "20px",
      sheet: "24px",
    },
    transitionDuration: {
      fast: "150ms",
      base: "220ms",
      slow: "300ms",
    },
  },
} as const;
