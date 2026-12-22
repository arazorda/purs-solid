import { hydrate, isServer as solidIsServer, render } from "@solidjs/web";

export const isServer = () => solidIsServer;

const toSolid = ({ onError, ...options }) => ({ ...options, onError: onError && ((error) => onError(error)()) });

export const renderImpl = (options, view, element) => render(view, element, undefined, toSolid(options));

export const hydrateImpl = (options, view, element) => hydrate(view, element, toSolid(options));
