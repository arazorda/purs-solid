const escapes = { "<": "\\u003c", ">": "\\u003e", "&": "\\u0026", "\u2028": "\\u2028", "\u2029": "\\u2029" };
export const scriptData = (payload) => JSON.stringify(payload).replace(/[<>&\u2028\u2029]/g, (c) => escapes[c]);
