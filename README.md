# The Mattson Album Wall Builder

Planner for an album art wall on picture-ledge shelves: search albums (iTunes Search API), tap to add, release-date order by default, drag to rearrange, overflow shelf, shelf rows and segments as settings, a printable install plan with measured positions, and printable QR tags that open each album in Spotify.

Live: https://the80swall.github.io/album-wall/

- Static page, served by GitHub Pages from `main`.
- Data: Supabase project `poster-wall`, tables `aw_walls` / `aw_albums` (separate from the 80s wall and Wade's poster wall). Schema in `supabase/schema.sql`.
- Exact Spotify album links: edge function `albumlink` (source in `supabase/functions/albumlink`) finds the Spotify album link: Spotify search if SPOTIFY_CLIENT_ID/SECRET secrets are set, otherwise MusicBrainz (no key, partial coverage). Falls back to a Spotify search link; any album's link can be pasted in by hand.
- Edit access: the wall's edit link (`?k=...`). Without it the page is view-only. `?cut=1` shows sheet-cutting math.
