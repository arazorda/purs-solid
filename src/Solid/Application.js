export const scriptData = (payload) => JSON.stringify(payload).replaceAll("<", "\\u003c");
