export const readAll = (stream) => () => new Response(stream).text();
