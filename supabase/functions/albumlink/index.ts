// Exact Spotify album link for an iTunes album id, via song.link (Odesli). No keys.
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Content-Type": "application/json" };
Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const { itunes_id } = await req.json();
    const id = String(itunes_id ?? "").replace(/\D/g, "");
    if (!id) return new Response(JSON.stringify({ error: "itunes_id required" }), { status: 400, headers: CORS });
    const r = await fetch(`https://api.song.link/v1-alpha.1/links?url=${encodeURIComponent("https://music.apple.com/us/album/" + id)}&userCountry=US`);
    if (!r.ok) return new Response(JSON.stringify({ spotify_url: null, status: r.status }), { headers: CORS });
    const j = await r.json();
    const s = j?.linksByPlatform?.spotify?.url ?? null;
    return new Response(JSON.stringify({ spotify_url: s && /^https:\/\/open\.spotify\.com\//.test(s) ? s : null }), { headers: CORS });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), { status: 500, headers: CORS });
  }
});
