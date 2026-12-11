export default {
  async fetch(request, env) {
    const path = new URL(request.url).pathname;
    const range = request.headers.get("Range");
    if (request.method !== "GET" || !range || !/^\/backing-tracks\/[a-z]+\.wav$/.test(path)) {
      return env.ASSETS.fetch(request);
    }

    const headers = new Headers(request.headers);
    headers.delete("Range");
    const asset = await env.ASSETS.fetch(new Request(request.url, { headers }));
    if (asset.status !== 200 || !asset.headers.get("Content-Type")?.startsWith("audio/")) return asset;
    const data = await asset.arrayBuffer();
    const size = data.byteLength;
    const match = /^bytes=(\d*)-(\d*)$/.exec(range);
    const invalid = () => new Response(null, {
      status: 416, headers: { "Content-Range": `bytes */${size}`, "Cache-Control": "no-store" },
    });
    if (!match || !(match[1] || match[2])) return invalid();
    const first = match[1] ? Number(match[1]) : Math.max(0, size - Number(match[2]));
    const last = match[1] && match[2] ? Math.min(size - 1, Number(match[2])) : size - 1;
    if (first > last || first >= size) return invalid();
    const responseHeaders = new Headers(asset.headers);
    responseHeaders.set("Accept-Ranges", "bytes");
    responseHeaders.set("Content-Length", String(last - first + 1));
    responseHeaders.set("Content-Range", `bytes ${first}-${last}/${size}`);
    return new Response(data.slice(first, last + 1), { status: 206, headers: responseHeaders });
  },
};
