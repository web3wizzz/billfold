import * as AccordionPrimitive from "@radix-ui/react-accordion";
import type { ComponentProps, ReactNode } from "react";
import { cn } from "../cn";
import { Icon } from "../icons";

export function Accordion(props: ComponentProps<typeof AccordionPrimitive.Root>) {
  return <AccordionPrimitive.Root {...props} />;
}

export function AccordionRow({
  value,
  title,
  children,
}: {
  value: string;
  title: string;
  children: ReactNode;
}) {
  return (
    <AccordionPrimitive.Item value={value} className="border-b border-line">
      <AccordionPrimitive.Header>
        <AccordionPrimitive.Trigger className="flex min-h-11 w-full items-center justify-between gap-3 py-3 text-left font-medium">
          {title}
          <Icon name="next" size={16} className="text-muted" />
        </AccordionPrimitive.Trigger>
      </AccordionPrimitive.Header>
      <AccordionPrimitive.Content className={cn("pb-3 text-sm leading-6 text-muted")}>{children}</AccordionPrimitive.Content>
    </AccordionPrimitive.Item>
  );
}
