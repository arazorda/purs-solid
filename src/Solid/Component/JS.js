export const undefinedValue = undefined;

const jsCallbackTag = Symbol.for("purs-solid/js-callback");

export const tagCallback = (fn) => ({ [jsCallbackTag]: fn });

export const lazyRealize = (realize) => (jsx) => () => realize(jsx);
