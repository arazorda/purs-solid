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
