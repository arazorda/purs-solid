import { formAction, useSubmissions } from "@solidjs/router";

export const formActionImpl = (name, run) => formAction((input) => run(input)(), name);

export const serverFormAction = (fn) => formAction(fn);

export const actionUrl = (form) => form.url;

export const useSubmissionsImpl = (form) => {
  const submissions = useSubmissions(form);
  return () => [...submissions];
};

export const onSubmitImpl = (form, hook) => {
  form.onSubmit((input) => hook(input)());
};

export const getFieldImpl = (name, form) => {
  const value = form.get(name);
  return typeof value === "string" ? value : null;
};
