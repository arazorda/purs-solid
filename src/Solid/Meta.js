import { createComponent } from "solid-js";

export {
  Link as linkComponent,
  Meta as metaComponent,
  Script as scriptComponent,
  Style as styleComponent,
  Title as titleComponent,
} from "@solidjs/meta";

export const tagImpl = (component, fields, [content]) => () => {
  const props = {};
  for (const field of fields) field(props);
  if (content) Object.defineProperty(props, "children", { get: content.read ?? content, enumerable: true });
  return createComponent(component, props);
};
