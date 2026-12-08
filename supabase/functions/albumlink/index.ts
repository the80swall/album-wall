// Exact Spotify album link for an album. No keys needed for the MusicBrainz path (partial coverage).
// If SPOTIFY_CLIENT_ID and SPOTIFY_CLIENT_SECRET secrets are set, uses Spotify's own search first (near-complete coverage).
const CORS = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Content-Type": "application/json" };
const UA = { "User-Agent": "AlbumWallBuilder/1.0 (https://github.com/the80swall/album-wall)", "Accept": "application/json" };
const norm = (s: string) => s.toLowerCase().replace(/\(.*?\)|\[.*?\]/g, "").replace(/[^a-z0-9]+/g, " ").trim();
const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
const ok = (u: unknown) => typeof u === "string" && /^https:\/\/open\.spotify\.com\/album\/[A-Za-z0-9]+/.test(u) ? u.replace(/\?.*$/, "") : null;

async function viaSpotify(title: string, artist: string) {
  const id = Deno.env.get("SPOTIFY_CLIENT_ID"), secret = Deno.env.get("SPOTIFY_CLIENT_SECRET");
  if (!id || !secret) return null;
  const t = await fetch("https://accounts.spotify.com/api/token", { method: "POST", headers: { "Authorization": "Basic " + btoa(id + ":" + secret), "Content-Type": "application/x-www-form-urlencoded" }, body: "grant_type=client_credentials" });
  if (!t.ok) return null;
  const { access_token } = await t.json();
  const q = `album:${title} artist:${artist}`;
  const r = await fetch(`https://api.spotify.com/v1/search?type=album&limit=10&market=US&q=${encodeURIComponent(q)}`, { headers: { Authorization: "Bearer " + access_token } });
  if (!r.ok) return null;
  const items = (await r.json())?.albums?.items ?? [];
  const nt = norm(title), na = norm(artist);
  const best = items.find((a: any) => norm(a.name) === nt && a.artists?.some((x: any) => na.includes(norm(x.name)) || norm(x.name).includes(na)))
    ?? items.find((a: any) => norm(a.name).startsWith(nt)) ?? items[0];
  return ok(best?.external_urls?.spotify);
}

async function viaMusicBrainz(title: string, artist: string) {
  const words = (x: string) => x.replace(/[^\p{L}\p{N}\s]/gu, " ").trim().split(/\s+/).filter((w) => !/^(and|the|&)$/i.test(w)).join(" ");
  const q = `releasegroup:"${title.replace(/["\\]/g, "")}" AND artist:(${words(artist)}) AND primarytype:album`;
  const s = await fetch("https://musicbrainz.org/ws/2/release-group?fmt=json&limit=3&query=" + encodeURIComponent(q), { headers: UA });
  if (!s.ok) return null;
  const groups = ((await s.json())["release-groups"] ?? []).filter((g: any) => g.score >= 90).slice(0, 2);
  for (const g of groups) {
    await sleep(1100);
    const b = await fetch(`https://musicbrainz.org/ws/2/release?fmt=json&limit=100&inc=url-rels&release-group=${g.id}`, { headers: UA });
    if (!b.ok) continue;
    for (const r of (await b.json()).releases ?? []) for (const rel of r.relations ?? []) { const u = ok(rel?.url?.resource); if (u) return u; }
  }
  return null;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: CORS });
  try {
    const { title, artist } = await req.json();
    const t = String(title ?? "").slice(0, 200), a = String(artist ?? "").slice(0, 200);
    if (!t) return new Response(JSON.stringify({ error: "title required" }), { status: 400, headers: CORS });
    let url = null, source = null;
    try { url = await viaSpotify(t, a); if (url) source = "spotify"; } catch (_) { /* fall through */ }
    if (!url) { try { url = await viaMusicBrainz(t, a); if (url) source = "musicbrainz"; } catch (_) { /* none */ } }
    return new Response(JSON.stringify({ spotify_url: url, source }), { headers: CORS });
  } catch (e) {
    return new Response(JSON.stringify({ error: String(e) }), { status: 500, headers: CORS });
  }
});
