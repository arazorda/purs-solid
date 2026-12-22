import { httpHeader, httpStatus } from "@solidjs/web";

export {
  httpHeader as httpHeaderImpl,
  httpStatus as httpStatusImpl,
  markSafeError,
  redirect as redirectImpl,
  reload as reloadImpl,
  respond as replyImpl,
} from "@solidjs/web";

export const httpStatusWithImpl = (code, text) => {
  httpStatus(code, text);
};

export const httpHeaderAppendImpl = (name, value) => {
  httpHeader(name, value, { append: true });
};
