import type { HTMLAttributes } from "react";
import { cn } from "../cn";

export function Skeleton({ className, ...props }: HTMLAttributes<HTMLDivElement>) {
  return <div className={cn("animate-pulse rounded-card bg-primary-soft", className)} {...props} />;
}
