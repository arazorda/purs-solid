import {
  browserHistory as solidBrowserHistory,
  createRouter,
  hashHistory as solidHashHistory,
  memoryHistory as solidMemoryHistory,
  useBeforeLeave,
  useIsRouting,
  useLocation,
  useMatch,
  useNavigate,
  useSearchParams,
} from "@solidjs/router";
import { createComponent, createMemo } from "solid-js";

const reader = (toMaybe, pattern) => (params) => {
  const record = {};
  for (const { name, optional } of pattern.segments) {
    if (name !== undefined) record[name] = optional ? toMaybe(params[name]) : (params[name] ?? "");
  }
  return record;
};

export const routeImpl = (toMaybe) => (pattern) => ({ preload }) => (render) => (children) => {
  const read = reader(toMaybe, pattern);
  return {
    path: pattern.path,
    component: (props) => render(createMemo(() => read(props.params)))(() => props.children)(),
    preload: preload && (({ params }) => preload(read(params))()),
    children: children.length > 0 ? children : undefined,
  };
};

export const createRouterImpl = (options) => createRouter(options);

export const routerViewImpl = (url) => (router) => (root) => () =>
  createComponent(router, { ...(url === null ? {} : { url }), children: (props) => root(() => props.children)() });

export const browserHistory = () => solidBrowserHistory();
export const hashHistory = () => solidHashHistory();
export const memoryHistory = (url) => () => solidMemoryHistory(url);

export const useLocationImpl = () => {
  const location = useLocation();
  return { pathname: () => location.pathname, search: () => location.search, hash: () => location.hash };
};

export const useSearchParamImpl = (name) => {
  const location = useLocation();
  const [, set] = useSearchParams();
  return {
    get: createMemo(() => new URLSearchParams(location.search).get(name)),
    set: (value) => set({ [name]: value }),
  };
};

export const useMatchImpl = (toMaybe, pattern) => {
  const read = reader(toMaybe, pattern);
  const match = useMatch(() => pattern.path);
  return createMemo(() => match() && read(match().params));
};

export const useIsRoutingImpl = () => useIsRouting();

export const useNavigateImpl = (options) => {
  const navigate = useNavigate();
  return (url) => () => { navigate(url, options); };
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
