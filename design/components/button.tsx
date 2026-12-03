import type { ButtonHTMLAttributes } from "react";
import { cn } from "../cn";

const variants = {
  primary: "bg-primary text-on-primary hover:bg-primary-hover",
  ghost: "bg-transparent text-primary",
  danger: "bg-error text-on-primary",
  soft: "bg-primary-soft text-primary",
} as const;

export function Button({
  variant = "primary",
  className,
  type = "button",
  ...props
}: ButtonHTMLAttributes<HTMLButtonElement> & { variant?: keyof typeof variants }) {
  return (
    <button
      type={type}
      className={cn(
        "inline-flex min-h-11 w-full items-center justify-center gap-2 rounded-button px-4 font-medium transition-colors duration-150 disabled:opacity-50",
        variants[variant],
        className,
      )}
      {...props}
    />
  );
}
