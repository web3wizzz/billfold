import { cn } from "../cn";
import { Icon, type IconName } from "../icons";

export function SegmentedControl<T extends string>({
  label,
  value,
  onChange,
  options,
}: {
  label: string;
  value: T;
  onChange: (value: T) => void;
  options: { value: T; label: string; icon?: IconName }[];
}) {
  return (
    <div role="radiogroup" aria-label={label} className="grid gap-1 rounded-card bg-primary-soft p-1" style={{ gridTemplateColumns: `repeat(${options.length}, minmax(0, 1fr))` }}>
      {options.map((option) => {
        const active = value === option.value;
        return (
          <button
            key={option.value}
            type="button"
            role="radio"
            aria-checked={active}
            aria-label={option.label}
            title={option.label}
            onClick={() => onChange(option.value)}
            className={cn(
              "grid h-11 place-items-center rounded-button text-sm font-medium transition-colors duration-150",
              active ? "bg-surface text-primary" : "text-muted",
            )}
          >
            {option.icon ? <Icon name={option.icon} size={18} /> : option.label}
          </button>
        );
      })}
    </div>
  );
}
