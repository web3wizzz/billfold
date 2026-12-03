export function LogoMark({ inverted = false, size = 28 }: { inverted?: boolean; size?: number }) {
  return (
    <svg width={size} height={size} viewBox="0 0 32 32" aria-hidden="true">
      <rect
        x="3"
        y="5"
        width="26"
        height="22"
        rx="6"
        fill={inverted ? "#ffffff" : "var(--primary)"}
      />
      <path
        d="M6 20 L16 12 L26 20"
        stroke={inverted ? "var(--indigo)" : "var(--bg)"}
        strokeWidth="1.6"
        fill="none"
      />
      <circle cx="23.5" cy="10" r="2.1" fill="var(--accent)" />
    </svg>
  );
}
