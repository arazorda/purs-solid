import {
  browserHistory as solidBrowserHistory,
  createRouter,
  eagerPreload as solidEagerPreload,
  hashHistory as solidHashHistory,
  intentPreload as solidIntentPreload,
  memoryHistory as solidMemoryHistory,
  pendingLinks as solidPendingLinks,
  tapPreload as solidTapPreload,
  useBeforeLeave,
  useInRouter,
  useIsRouting,
  useLinkState,
  useLocation,
  useMatch,
  useNavigate,
  usePreloadRoute,
  useSearchParams,
  viewportPreload as solidViewportPreload,
} from "@solidjs/router";
import { createComponent, createMemo } from "solid-js";

const reader = (toMaybe, pattern) => (params) => {
  const record = {};
  for (const { name, optional } of pattern.segments) {
    if (name !== undefined) record[name] = optional ? toMaybe(params[name]) : (params[name] ?? "");
  }
  return record;
};

const wrapLocation = (location) => ({
  pathname: () => location.pathname,
  search: () => location.search,
  hash: () => location.hash,
});

export const routeImpl = (toMaybe) => (parseIntent) => (pattern) => ({ preload, preloadWith }) => (render) => (children) => {
  const read = reader(toMaybe, pattern);
  const runPreload = (preload || preloadWith) && (({ params, location, intent }) => {
    const parsed = read(params);
    if (preload) preload(parsed)();
    if (preloadWith) preloadWith({ params: parsed, location: wrapLocation(location), intent: parseIntent(intent) })();
  });
  return {
    path: pattern.path,
    component: (props) => render(createMemo(() => read(props.params)))(() => props.children)(),
    preload: runPreload,
    children: children.length > 0 ? children : undefined,
  };
};

export const createRouterImpl = (options) => createRouter(options);

export const intentPreloadImpl = (options) => solidIntentPreload(options);
export const tapPreloadImpl = (options) => solidTapPreload(options);
export const viewportPreloadImpl = (options) => solidViewportPreload(options);
export const eagerPreloadImpl = (options) => solidEagerPreload(options);
export const pendingLinks = solidPendingLinks;

export const routerViewImpl = (url) => (router) => (root) => () =>
  createComponent(router, { ...(url === null ? {} : { url }), children: (props) => root(() => props.children)() });

export const browserHistory = () => solidBrowserHistory();
export const hashHistory = () => solidHashHistory();
export const memoryHistory = (url) => () => solidMemoryHistory(url);

export const useLocationImpl = () => wrapLocation(useLocation());

export const useInRouterImpl = () => useInRouter();

export const useSearchParamImpl = (options, name) => {
  const location = useLocation();
  const [, set] = useSearchParams();
  return {
    get: createMemo(() => new URLSearchParams(location.search).get(name)),
    set: (value) => set({ [name]: value }, options),
  };
};

export const useSearchParamAllImpl = (name) => {
  const location = useLocation();
  return createMemo(() => new URLSearchParams(location.search).getAll(name));
};

export const useSearchParamsImpl = (options) => {
  const location = useLocation();
  const [, set] = useSearchParams();
  return {
    get: createMemo(() => {
      const record = Object.create(null);
      for (const [key, value] of new URLSearchParams(location.search)) {
        if (!(key in record)) record[key] = value;
      }
      return record;
    }),
    set: (values) => set(values, options),
  };
};

export const useMatchImpl = (toMaybe, pattern) => {
  const read = reader(toMaybe, pattern);
  const match = useMatch(() => pattern.path);
  return createMemo(() => match() && read(match().params));
};

export const useIsRoutingImpl = () => useIsRouting();

export const useLinkStateImpl = (options, target) => {
  const state = useLinkState(target, options);
  return { active: state.active, current: state.current, pending: state.pending };
};

export const useNavigateImpl = (options) => {
  const navigate = useNavigate();
  return (url) => () => { navigate(url, options); };
};

export const useNavigateGoImpl = () => {
  const navigate = useNavigate();
  return (delta) => () => { navigate(delta); };
};

export const usePreloadRouteImpl = () => {
  const preload = usePreloadRoute();
  return (url) => (options) => () => { preload(url, options); };
};

export const useBeforeLeaveImpl = (listener) => {
  useBeforeLeave((event) => {
    listener({
      to: String(event.to),
      preventDefault: () => event.preventDefault(),
      retry: () => event.retry(true),
    })();
  });
};
