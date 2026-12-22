import { hydrate, isDev as solidIsDev, isServer as solidIsServer, render } from "@solidjs/web";
import { configureClientErrors, isHydrating as solidIsHydrating, onHydrationEnd } from "solid-js";

export const isServer = () => solidIsServer;

export const isDev = () => solidIsDev;

export const isHydrating = () => solidIsHydrating();

export const onHydrationEndImpl = (callback) => {
  onHydrationEnd(() => callback());
};

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

export const configureClientErrorsImpl = (onError) => {
  configureClientErrors({ onError: onError ? (error) => { onError(toError(error))(); } : undefined });
};

const toSolid = ({ onError, ...options }) => ({ ...options, onError: onError && ((error) => onError(toError(error))()) });

export const renderImpl = (options, view, element) => render(view, element, undefined, toSolid(options));

export const hydrateImpl = (options, view, element) => hydrate(view, element, toSolid(options));
