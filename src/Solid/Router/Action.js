import { formAction, useSubmissions } from "@solidjs/router";

const toFormData = (value) => {
  if (value instanceof FormData) return value;
  const data = new FormData();
  if (value instanceof URLSearchParams) {
    for (const [name, field] of value) data.append(name, field);
  }
  return data;
};

const toError = (error) => (error instanceof Error ? error : new Error(String(error)));

const wrapSubmission = (submission) => ({
  input: toFormData(Array.isArray(submission.input) ? submission.input[0] : submission.input),
  result: submission.result ?? null,
  error: submission.error == null ? null : toError(submission.error),
  clear: () => { submission.clear(); },
  retry: () => { submission.retry().catch(() => {}); },
});

export const formActionImpl = (name, run) => formAction((input) => run(input)(), name);

export const serverFormAction = (fn) => formAction(fn);

export const actionUrl = (form) => form.url;

export const useSubmissionsImpl = (form) => {
  const submissions = useSubmissions(form);
  return () => [...submissions].map(wrapSubmission);
};

export const useSubmissionsWhereImpl = (form, predicate) => {
  const submissions = useSubmissions(form, (input) => predicate(toFormData(Array.isArray(input) ? input[0] : input)));
  return () => [...submissions].map(wrapSubmission);
};

export const onSubmitImpl = (form, hook) => {
  form.onSubmit((input) => hook(input)());
};

export const onSettledImpl = (form, hook) => {
  form.onSettled((submission) => hook(wrapSubmission(submission))());
};

export const getFieldImpl = (name, form) => {
  const value = form.get(name);
  return typeof value === "string" ? value : null;
};

export const getFieldsImpl = (name, form) =>
  form.getAll(name).filter((value) => typeof value === "string");

export const getFileImpl = (name, form) => {
  const value = form.get(name);
  return typeof File !== "undefined" && value instanceof File ? value : null;
};

export const getFilesImpl = (name, form) =>
  typeof File === "undefined" ? [] : form.getAll(name).filter((value) => value instanceof File);
