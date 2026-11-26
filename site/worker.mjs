// The landing page is plain files. This small entry only makes sure it is never read over an unencrypted
// connection: http is sent on to https, everything else is answered from ./public.
export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    if (url.protocol === "http:" && url.hostname !== "localhost" && url.hostname !== "127.0.0.1") {
      return Response.redirect("https://" + url.host + url.pathname + url.search, 308);
    }
    return env.ASSETS.fetch(request);
  },
};
