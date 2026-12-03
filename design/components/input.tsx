import type { InputHTMLAttributes, ReactNode } from "react";
import { cn } from "../cn";

export function Input({
  label,
  className,
  ...props
}: InputHTMLAttributes<HTMLInputElement> & { label?: ReactNode }) {
  const field = (
    <input
      className={cn(
        "min-h-12 w-full rounded-input border border-line bg-surface px-3 text-base text-ink outline-none transition-colors duration-150",
        className,
      )}
      {...props}
    />
  );
  if (!label) return field;
  return (
    <label className="block">
      <span className="mb-1 block text-sm font-medium text-muted">{label}</span>
      {field}
    </label>
  );
}
