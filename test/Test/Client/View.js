import { createComponent } from "solid-js";
import { dynamic } from "@solidjs/web";

// What a component compiled from JSX does with its props.
export const meter = (props) =>
  createComponent(dynamic(() => "button"), {
    onClick: () => props.onReset(0),
    get children() {
      return [props.value === undefined ? "?" : () => `${props.value} ${props.label ?? "none"} `, props.children];
    },
  });

export const panel = (props) =>
  createComponent(dynamic(() => "div"), {
    get children() {
      return [
        createComponent(dynamic(() => "button"), {
          onClick: () => {
            props.onSave?.(props.value + 1);
            props.onClose?.();
          },
          children: () => String(props.value),
        }),
        ...(props.children ?? []),
      ];
    },
  });

// Invokes an ExportedJsComponent the way compiled Solid JSX does: with property
// getters for reactive values/children and plain JS callbacks.
export const invokeExported = (Comp) => (getCount) => (onBump) => (onDone) => (child) => () =>
  createComponent(Comp, {
    get count() {
      return getCount();
    },
    onBump: (n) => onBump(n)(),
    onDone: () => onDone(),
    get children() {
      return child();
    },
  });
