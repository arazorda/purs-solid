import { isResponseEnvelope, respond } from "@solidjs/web";
import { formAction as createFormAction, useAction, useSubmissions } from "@solidjs/router";

// Box every value-carrying reply so PureScript `Unit` (`undefined`) and `null`
// are preserved distinctly from redirect/reload (`undefined`).
class Box {
  constructor(value) {
    this.value = value;
  }
}

const formTag = Symbol.for("purs-solid/form-action");

const normalizeInput = (act, input) => {
  if (act[formTag] && input instanceof URLSearchParams) {
    const fd = new FormData();
    for (const [k, v] of input) fd.append(k, v);
    return fd;
  }
  return input;
};

const boxReply = (reply) => {
  if (isResponseEnvelope(reply)) {
    return respond(new Box(reply.value), { status: reply.status, statusText: reply.statusText, headers: reply.headers });
  }
  return reply instanceof Response ? reply : new Box(reply);
};

export const routerActionImpl = (name, run) => {
  let act;
  act = createFormAction(async (input) => boxReply(await run(normalizeInput(act, input))()), name);
  return act;
};

export const serverActionImpl = (fn) => (encode) => (decode) => {
  let act;
  const run = async (input) => {
    const result = await fn(encode(normalizeInput(act, input)));
    if (result === undefined) return undefined;
    if (isResponseEnvelope(result)) {
      return respond(new Box(decode(result.value)()), { status: result.status, statusText: result.statusText, headers: result.headers });
    }
    if (result instanceof Response) {
      if ((result.status >= 300 && result.status < 400) || result.status === 204 || result.headers.has("x-location")) {
        return result;
      }
      const type = result.headers.get("content-type") ?? "";
      if (type.includes("application/json")) {
        const json = await result.json();
        return respond(new Box(decode(json)()), { status: result.status, statusText: result.statusText, headers: result.headers });
      }
      return result;
    }
    return new Box(decode(result)());
  };
  act = createFormAction(Object.assign(run, { url: fn.url }));
  return act;
};

export const formActionImpl = (act) => {
  act[formTag] = true;
  return act.url;
};

const unbox = (just, nothing, value) => (value instanceof Box ? just(value.value) : nothing);

export const useActionImpl = (just, nothing, act) => () => {
  const run = useAction(act);
  return (input) => () => run(input).then((value) => unbox(just, nothing, value));
};

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

const toRep = (just, nothing) => (submission) => ({
  input: submission.input[0],
  result: unbox(just, nothing, submission.result),
  error: submission.error == null ? null : toError(submission.error),
  clear: () => submission.clear(),
  retry: () => submission.retry().then((value) => unbox(just, nothing, value)),
});

export const useSubmissionsImpl = (just, nothing, act) => () => {
  const submissions = useSubmissions(act);
  const convert = toRep(just, nothing);
  return () => Array.from(submissions, convert);
};

export const onSubmitImpl = (act, hook) => {
  act.onSubmit((input) => hook(input)());
};

export const onSettledImpl = (just, nothing, act, hook) => {
  const convert = toRep(just, nothing);
  act.onSettled((submission) => hook(convert(submission))());
};
