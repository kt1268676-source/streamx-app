/**
 * StreamX — public IMDb ratings lookup.
 *
 * GET /functions/v1/imdb-ratings?imdb_id=tt5607616
 * GET /functions/v1/imdb-ratings?title=Re%20Zero&year=2019
 *
 * Live data path (verified): r.jina.ai renders the IMDb title page as HTML
 * with the JSON-LD aggregateRating block intact. Title→ID resolution uses
 * IMDb's own sg.media-imdb.com suggestion endpoint. Both are read-only
 * public requests, so this function is deployed with verify_jwt = false.
 *
 * TMDB vote_average / vote_count are deliberately never used here — they
 * are not IMDb ratings even though the TMDB proxy also exposes imdb_id.
 */

const UA =
  "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 " +
  "(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 StreamX/1.0";

const CORS_HEADERS: Record<string, string> = {
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-return-format",
  "Access-Control-Allow-Methods": "GET, OPTIONS",
  "Cache-Control":
    "public, max-age=3600, s-maxage=86400, stale-while-revalidate=604800",
  "X-Content-Type-Options": "nosniff",
  "X-Frame-Options": "DENY",
  "Referrer-Policy": "no-referrer",
  "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'",
  "Vary": "Origin",
};

const RATE_WINDOW_MS = 60_000;
const RATE_LIMIT = 30;
const requestCounts = new Map<string, { startedAt: number; count: number }>();

function responseHeaders(req: Request): Record<string, string> {
  const headers = { ...CORS_HEADERS };
  const origin = req.headers.get("Origin");
  const allowed = (Deno.env.get("ALLOWED_ORIGINS") || "")
    .split(",").map((value) => value.trim()).filter(Boolean);
  if (origin && allowed.includes(origin)) headers["Access-Control-Allow-Origin"] = origin;
  return headers;
}

function isRateLimited(req: Request): boolean {
  const ip = req.headers.get("x-forwarded-for")?.split(",")[0].trim() || "unknown";
  const now = Date.now();
  const current = requestCounts.get(ip);
  if (!current || now - current.startedAt >= RATE_WINDOW_MS) {
    requestCounts.set(ip, { startedAt: now, count: 1 });
    return false;
  }
  current.count += 1;
  return current.count > RATE_LIMIT;
}

function json(body: unknown, req: Request, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...responseHeaders(req), "Content-Type": "application/json; charset=utf-8" },
  });
}

function error(message: string, req: Request, status: number): Response {
  return json({ error: message }, req, status);
}

/** Lowercase, strip accents/punctuation, collapse whitespace. */
function norm(value: string): string {
  return value
    .toLowerCase()
    .normalize("NFKD")
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^a-z0-9]+/g, " ")
    .trim();
}

function yearOf(item: Record<string, unknown>): number | null {
  if (typeof item.y === "number") return item.y;
  const yr = typeof item.yr === "string" ? item.yr : "";
  const match = yr.match(/\d{4}/);
  return match ? parseInt(match[0], 10) : null;
}

/**
 * Resolve a (title, year) pair to an IMDb ID using IMDb's suggestion API.
 * Accuracy rules (regional titles, anime, donghua often collide with fan
 * videos and reaction uploads):
 *  - only feature-length / series types are candidates (video, podcast,
 *    music video, short review uploads are rejected outright);
 *  - exact normalized title equality wins by a wide margin;
 *  - a matching year is a strong bonus, a conflicting year a strong penalty;
 *  - candidates with extra words around the query (e.g. "... Reactions",
 *    "Review", "Trailer") are penalised so a reaction video never supplies
 *    the rating for a real show.
 */
async function resolveId(
  title: string,
  year: number | null,
): Promise<string | null> {
  const query = norm(title);
  if (!query) return null;

  const rejectedQid = /(?:^|[^a-z])(video|short|podcast|musicvideo|episode)(?:$|[^a-z])/i;
  const extraWordPenalty = /(review|reaction|trailer|analysis|recap|explained|spoiler|clip|compilation|meme)/;

  const first = encodeURIComponent(query.charAt(0));
  const endpoint =
    "https://v3.sg.media-imdb.com/suggestion/" +
    first + "/" + encodeURIComponent(query) + ".json";

  const response = await fetch(endpoint, {
    headers: { "User-Agent": UA, Accept: "application/json" },
  });
  if (!response.ok) return null;

  const payload = await response.json();
  const items: Record<string, unknown>[] = Array.isArray(payload?.d)
    ? payload.d
    : [];

  let best: { id: string; score: number } | null = null;
  for (const item of items) {
    const id = String(item.id ?? "");
    if (!/^tt\d{1,10}$/.test(id)) continue;
    const qid = String(item.qid ?? "");
    if (qid && rejectedQid.test(qid)) continue;

    const name = norm(String(item.l ?? ""));
    let score: number;
    if (name === query) score = 120;
    else if (name.startsWith(query + " ") || name.endsWith(" " + query)) score = 70;
    else if (name.includes(query) || query.includes(name)) score = 45;
    else continue;

    if (extraWordPenalty.test(name) && name !== query) score -= 60;
    // Penalise candidates whose title is much longer than the query — the
    // real work is usually the shortest exact match.
    const lengthDelta = Math.abs(name.length - query.length);
    if (lengthDelta > 12) score -= Math.min(40, lengthDelta - 12);

    const itemYear = yearOf(item);
    if (year && itemYear) {
      if (itemYear === year) score += 30;
      else if (Math.abs(itemYear - year) <= 1) score += 10;
      else score -= 40;
    }
    if (qid === "tvSeries" || qid === "movie" || qid === "tvMiniSeries") score += 2;

    if (score < 40) continue;
    if (!best || score > best.score) best = { id, score };
  }
  return best?.id ?? null;
}

interface ParsedRating {
  score: number;
  votes: number;
  title: string | null;
  year: number | null;
}

/** Parse aggregateRating from the JSON-LD embedded in the Jina HTML body. */
function parseRating(text: string): ParsedRating | null {
  const body = text
    .replace(/&quot;/g, '"')
    .replace(/&#39;|&apos;/g, "'")
    .replace(/\\"/g, '"');

  let block = "";
  const local = /"aggregateRating"\s*:\s*\{([^}]*)\}/s.exec(body);
  if (local) {
    block = local[1];
  } else {
    // Fallback: the verified Jina shape (ratingCount before ratingValue).
    const broad =
      /"aggregateRating"\s*:\s*\{[^}]*"ratingCount"\s*:\s*"?(\d[\d,]*)"?[^}]*"ratingValue"\s*:\s*"?(\d+(?:\.\d+)?)"?[^}]*\}/s.exec(
        body,
      );
    if (!broad) return null;
    const votes = parseInt(broad[1].replace(/,/g, ""), 10);
    const score = parseFloat(broad[2]);
    if (!Number.isFinite(votes) || !Number.isFinite(score)) return null;
    return { score, votes, title: null, year: null };
  }

  const votesMatch = /"ratingCount"\s*:\s*"?(\d[\d,]*)"?/.exec(block);
  const scoreMatch =
    /"ratingValue"\s*:\s*"?(\d+(?:\.\d+)?)"?/.exec(block);
  if (!votesMatch || !scoreMatch) return null;

  const votes = parseInt(votesMatch[1].replace(/,/g, ""), 10);
  const score = parseFloat(scoreMatch[1]);
  if (!Number.isFinite(votes) || !Number.isFinite(score)) return null;

  const nameMatch = /"name"\s*:\s*"([^"]+)"/.exec(body);
  const yearMatch = /"(?:datePublished|copyrightYear)"\s*:\s*"?(\d{4})/.exec(
    body,
  );
  return {
    score,
    votes,
    title: nameMatch ? nameMatch[1] : null,
    year: yearMatch ? parseInt(yearMatch[1], 10) : null,
  };
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: responseHeaders(req) });
  }
  if (isRateLimited(req)) return error("rate limit exceeded", req, 429);
  if (req.method !== "GET") {
    return error("method not allowed", req, 405);
  }

  const url = new URL(req.url);
  const rawId = (url.searchParams.get("imdb_id") || "").trim();
  const title = (url.searchParams.get("title") || "").trim();
  const rawYear = (url.searchParams.get("year") || "").trim();
  const year = /^\d{4}$/.test(rawYear) ? parseInt(rawYear, 10) : null;

  let imdbId = "";
  if (rawId) {
    if (!/^tt\d{1,10}$/.test(rawId)) {
      return error("invalid imdb_id", req, 400);
    }
    imdbId = rawId;
  } else if (title) {
    try {
      imdbId = (await resolveId(title, year)) || "";
    } catch (e) {
      console.error("IMDb suggestion lookup failed", e);
      return error("imdb id resolution failed", req, 502);
    }
    if (!imdbId) return error("imdb id not found for title", req, 404);
  } else {
    return error("provide imdb_id or title", req, 400);
  }

  try {
    const response = await fetch(
      "https://r.jina.ai/https://www.imdb.com/title/" + imdbId + "/",
      {
        headers: {
          "User-Agent": UA,
          "X-Return-Format": "html",
          Accept: "text/html,application/xhtml+xml",
        },
      },
    );
    if (!response.ok) {
      return error("imdb fetch failed (" + response.status + ")", req, 502);
    }
    const parsed = parseRating(await response.text());
    if (!parsed) {
      return error("aggregateRating not found", req, 404);
    }
    return json({
      imdb_id: imdbId,
      score: parsed.score,
      votes: parsed.votes,
      title: title || parsed.title,
      year: year ?? parsed.year,
      source: "jina_imdb_html",
      fetched_at: new Date().toISOString(),
    });
  } catch (e) {
    console.error("IMDb ratings fetch failed", e);
    return error("imdb ratings unavailable", req, 502);
  }
});
