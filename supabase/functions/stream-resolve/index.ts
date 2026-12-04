const PROVIDERS = {
  salt: { base: "https://animesalt.cx/", ref: "https://animesalt.cx/" },
  world: { base: "https://watchanimeworld.one/", ref: "https://watchanimeworld.one/" },
};
const UA = "Mozilla/5.0 (Linux; Android 15; 23076PC4BI) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/130.0 Mobile Safari/537.36";
const M3U8_HEADERS = {
  "Content-Type": "application/vnd.apple.mpegurl",
  "Cache-Control": "no-store",
};
// SECURITY (SA-003): merge.m3u8 must never fetch internal/metadata hosts.
const PRIVATE_HOST = /^(localhost|127\.|10\.|192\.168\.|169\.254\.|172\.(1[6-9]|2\d|3[01])\.|0\.|\[::1\]|\[fc|\[fe80|.*\.local$|.*\.internal$)/i;

function assertPublicUrl(raw) {
  let u;
  try { u = new URL(raw); } catch (_) { throw new Error("bad url"); }
  if (u.protocol !== "https:" && u.protocol !== "http:") throw new Error("bad scheme");
  if (PRIVATE_HOST.test(u.hostname)) throw new Error("private host blocked");
  return u;
}

async function mergeSignature(u, v) {
  const secret = Deno.env.get("STREAM_RESOLVE_MERGE_SECRET");
  if (!secret) return null; // optional; private-host block still applies
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(u + "|" + v));
  return Array.from(new Uint8Array(sig)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

const LANG_CODES = {
  hindi: "hin", tamil: "tam", telugu: "tel", english: "eng", japanese: "jpn",
  bengali: "ben", malayalam: "mal", marathi: "mar", kannada: "kan", korean: "kor",
};
// ISO 639-1 / loose aliases → 639-2 codes used in CDN renditions
const LANG_ALIAS = {
  hi: "hin", ta: "tam", te: "tel", en: "eng", ja: "jpn",
  bn: "ben", ml: "mal", mr: "mar", kn: "kan", ko: "kor",
  hindi: "hin", tamil: "tam", telugu: "tel", english: "eng", japanese: "jpn",
};
// HOTFIX 8 smart fallback: dubs first, subs/original last
const FALLBACK_CHAIN = ["hin", "tam", "tel", "jpn", "eng"];

function iframeSrc(html) {
  const m = /<iframe[^>]*\ssrc=["']?([^"' >\s]+)/i.exec(html);
  if (!m) return null;
  return m[1].startsWith("//") ? "https:" + m[1] : m[1];
}

/** Fetch with an abort timeout so one slow provider never stalls playback. */
async function fetchTimed(url, init, ms = 15000) {
  // SECURITY: every outbound fetch passes the public-host check.
  assertPublicUrl(url);
  const ctl = new AbortController();
  const timer = setTimeout(() => ctl.abort(), ms);
  try {
    // SECURITY: never follow a redirect into an internal/private host.
    return await fetch(url, { ...init, signal: ctl.signal, redirect: "manual" });
  } finally {
    clearTimeout(timer);
  }
}

async function resolveSite(site, slug, ep, isMovie) {
  const p = PROVIDERS[site];
  if (!p) return null;
  const pageUrl = isMovie
    ? p.base + "movies/" + slug + "/"
    : p.base + "episode/" + slug + "-" + ep + "/";
  const page = await fetchTimed(pageUrl, { headers: { "User-Agent": UA, "Referer": p.ref } });
  if (!page.ok) return null;
  const html = await page.text();
  const embed = iframeSrc(html);
  if (!embed) return null;
  let eu;
  try { eu = new URL(embed); } catch (_) { return null; }
  const id = eu.pathname.split("/").filter(Boolean).pop() || "";
  if (!id) return null;
  const gv = await fetchTimed(eu.origin + "/player/index.php?data=" + encodeURIComponent(id) + "&do=getVideo", {
    method: "POST",
    headers: {
      "User-Agent": UA,
      "Referer": embed,
      "Origin": eu.origin,
      "Content-Type": "application/x-www-form-urlencoded",
      "X-Requested-With": "XMLHttpRequest",
    },
    body: new URLSearchParams({ hash: id, r: p.ref }).toString(),
  });
  if (!gv.ok) return null;
  let j;
  try { j = await gv.json(); } catch (_) { return null; }
  const src = String(j.securedLink || j.videoSource || "");
  if (!/^https?:\/\/.+/.test(src)) return null;
  return src;
}

/** Resolve the master playlist URL for one episode, trying both providers. */
async function resolveMaster(site, slug, ep, isMovie) {
  const order = site === "salt" ? ["salt", "world"] : ["world", "salt"];
  for (const s of order) {
    let src = null;
    try { src = await resolveSite(s, slug, ep, isMovie); } catch (_) { src = null; }
    if (src) return src;
  }
  return null;
}

function normLang(v) {
  const l = (v || "").toLowerCase().trim();
  return LANG_ALIAS[l] || l;
}

// all LANGUAGE codes present among renditions of one type (AUDIO/SUBTITLES)
function availableLanguages(lines, type) {
  const typeRe = new RegExp("^#EXT-X-MEDIA:TYPE=" + type + "[,:]", "i");
  const out = [];
  for (const line of lines) {
    if (!typeRe.test(line)) continue;
    const m = /LANGUAGE="([^"]*)"/i.exec(line);
    const code = normLang(m && m[1]);
    if (code && out.indexOf(code) === -1) out.push(code);
  }
  return out;
}

// smart target selection: requested dub > Hindi > Tamil > Telugu > English
// > Japanese > whatever exists. null → playlist has no LANGUAGE metadata.
function pickTargetAudio(lines, requested) {
  const langs = availableLanguages(lines, "AUDIO");
  if (requested && langs.indexOf(requested) !== -1) return requested;
  for (const code of FALLBACK_CHAIN) {
    if (langs.indexOf(code) !== -1) return code;
  }
  return langs[0] || null;
}

// set DEFAULT/AUTOSELECT=YES on the FIRST rendition matching target, NO on the
// rest of that type — exactly one default track, players never go silent.
function setDefaultFlags(lines, type, targetLang) {
  const typeRe = new RegExp("^#EXT-X-MEDIA:TYPE=" + type + "[,:]", "i");
  let matched = false;
  return lines.map((line) => {
    if (!typeRe.test(line)) return line;
    const m = /LANGUAGE="([^"]*)"/i.exec(line);
    const code = normLang(m && m[1]);
    const isMatch = !matched && code === targetLang;
    if (isMatch) matched = true;
    let l = line
      .replace(/DEFAULT=(YES|NO)/i, "DEFAULT=" + (isMatch ? "YES" : "NO"))
      .replace(/AUTOSELECT=(YES|NO)/i, "AUTOSELECT=" + (isMatch ? "YES" : "NO"));
    if (!/DEFAULT=/i.test(l)) {
      l = l.replace(new RegExp("(TYPE=" + type + ",)", "i"),
        "$1DEFAULT=" + (isMatch ? "YES" : "NO") + ",");
    }
    if (!/AUTOSELECT=/i.test(l)) {
      l = l.replace(/(DEFAULT=(YES|NO),)/i,
        "$1AUTOSELECT=" + (isMatch ? "YES" : "NO") + ",");
    }
    return l;
  });
}

// HOTFIX 8: scan the master for available audio languages, pick the smart
// target (requested dub or fallback chain), flag exactly one DEFAULT track.
// Japanese-audio fallback also promotes English subtitles when present.
function rewriteMaster(masterText, cdnOrigin, langCode) {
  const lines = masterText.split("\n");
  const target = pickTargetAudio(lines, langCode);
  let out = target ? setDefaultFlags(lines, "AUDIO", target).join("\n") : masterText;
  if (target === "jpn") {
    const subs = availableLanguages(masterText.split("\n"), "SUBTITLES");
    if (subs.indexOf("eng") !== -1) {
      out = setDefaultFlags(out.split("\n"), "SUBTITLES", "eng").join("\n");
    }
  }
  out = out.replace(/URI="(\/hls\/[^"]*)"/g, (_m, p1) => 'URI="' + cdnOrigin + p1 + '"');
  out = out.split("\n").map((l) => (l.startsWith("/hls/") ? cdnOrigin + l : l)).join("\n");
  return out;
}

/** `URI="..."` value of one master line, or "". */
function uriOf(line) {
  const m = /URI="([^"]*)"/i.exec(line);
  return m ? m[1] : "";
}

/**
 * Director's Cut support.
 *
 * The upstream catalogue only carries the original 25 episodes; the 13-part
 * Director's Cut is two original episodes joined at the cut. Because the
 * files are plain MPEG-TS and every media playlist is absolute, a combined
 * manifest is enough for the player to treat the pair as one 45–50 minute
 * episode: the master below points each rendition at `merge.m3u8`, which
 * concatenates the two media playlists with an `EXT-X-DISCONTINUITY`.
 */
async function buildDcMaster(masterA, originA, masterB, originB, mergeBase) {
  const linesA = masterA.split("\n");
  const linesB = masterB.split("\n");

  const absolute = (uri, origin) => {
    try { return new URL(uri, origin).toString(); } catch (_) { return uri; }
  };

  // index B renditions by TYPE+LANGUAGE and by variant order
  const bMedia = new Map();
  const bVariants = [];
  for (let i = 0; i < linesB.length; i++) {
    const line = linesB[i];
    if (line.startsWith("#EXT-X-MEDIA:")) {
      const type = (/TYPE=([A-Z]+)/i.exec(line) || [])[1] || "";
      const lang = normLang((/LANGUAGE="([^"]*)"/i.exec(line) || [])[1]);
      bMedia.set(type + "|" + lang, absolute(uriOf(line), originB));
    } else if (line.startsWith("#EXT-X-STREAM-INF:")) {
      const next = linesB[i + 1];
      if (next) bVariants.push(absolute(next.trim(), originB));
    }
  }

  const out = [];
  let variantIndex = 0;
  for (let i = 0; i < linesA.length; i++) {
    const line = linesA[i];
    if (line.startsWith("#EXT-X-MEDIA:")) {
      const type = (/TYPE=([A-Z]+)/i.exec(line) || [])[1] || "";
      const lang = normLang((/LANGUAGE="([^"]*)"/i.exec(line) || [])[1]);
      const aUri = absolute(uriOf(line), originA);
      if (type === "AUDIO" && aUri) {
        const bUri = bMedia.get("AUDIO|" + lang) || bMedia.get("AUDIO|" + normLang("jpn"));
        if (bUri) {
          const merged = new URL(mergeBase);
          merged.searchParams.set("u", aUri);
          merged.searchParams.set("v", bUri);
          const sig = await mergeSignature(aUri, bUri);
          if (sig) merged.searchParams.set("sig", sig);
          out.push(line.replace(/URI="[^"]*"/i, 'URI="' + merged.toString() + '"'));
          continue;
        }
      }
      out.push(line); // subtitles keep part-one timings (best effort)
      continue;
    }
    if (line.startsWith("#EXT-X-STREAM-INF:")) {
      out.push(line);
      const next = linesA[i + 1];
      if (next && !next.startsWith("#")) {
        const aUri = absolute(next.trim(), originA);
        const bUri = bVariants[variantIndex] || bVariants[0];
        variantIndex++;
        if (bUri) {
          const merged = new URL(mergeBase);
          merged.searchParams.set("u", aUri);
          merged.searchParams.set("v", bUri);
          const sig = await mergeSignature(aUri, bUri);
          if (sig) merged.searchParams.set("sig", sig);
          out.push(merged.toString());
        } else {
          out.push(aUri);
        }
        i++; // consumed the URI line
      }
      continue;
    }
    out.push(line);
  }
  return out.join("\n");
}

/** Concatenate two media playlists into one, absolutising relative URIs. */
function mergeMedia(playlistA, baseA, playlistB, baseB) {
  const parse = (text, base) => {
    const lines = text.split("\n");
    let target = 0;
    const body = [];
    for (let i = 0; i < lines.length; i++) {
      const raw = lines[i];
      const line = raw.trim();
      if (!line) continue;
      if (line.startsWith("#EXTM3U") || line.startsWith("#EXT-X-VERSION")) continue;
      if (line.startsWith("#EXT-X-TARGETDURATION:")) {
        target = Math.max(target, parseInt(line.split(":")[1], 10) || 0);
        continue;
      }
      if (line.startsWith("#EXT-X-MEDIA-SEQUENCE:") ||
          line.startsWith("#EXT-X-DISCONTINUITY-SEQUENCE:") ||
          line === "#EXT-X-ENDLIST" ||
          line === "#EXT-X-INDEPENDENT-SEGMENTS" ||
          line === "#EXT-X-PLAYLIST-TYPE:VOD") continue;
      if (!line.startsWith("#")) {
        try { body.push(new URL(line, base).toString()); } catch (_) { body.push(line); }
      } else {
        body.push(line);
      }
    }
    return { target, body };
  };

  const a = parse(playlistA, baseA);
  const b = parse(playlistB, baseB);
  const target = Math.max(a.target, b.target, 2);
  return [
    "#EXTM3U",
    "#EXT-X-VERSION:3",
    "#EXT-X-TARGETDURATION:" + target,
    "#EXT-X-MEDIA-SEQUENCE:0",
    ...a.body,
    "#EXT-X-DISCONTINUITY",
    ...b.body,
    "#EXT-X-ENDLIST",
  ].join("\n");
}

Deno.serve(async (req) => {
  const url = new URL(req.url);
  const site = (url.searchParams.get("site") || "salt").toLowerCase();
  const mode = (url.searchParams.get("mode") || "episode").toLowerCase();
  const slug = (url.searchParams.get("slug") || "").toLowerCase().replace(/[^a-z0-9%._-]/g, "");
  const ep = (url.searchParams.get("ep") || "1x1").replace(/[^0-9x]/g, "") || "1x1";
  const langRaw = (url.searchParams.get("lang") || "").toLowerCase().replace(/[^a-z]/g, "");
  const langCode = LANG_ALIAS[langRaw] || LANG_CODES[langRaw] || (/^(hin|tam|tel|eng|jpn|ben|mal|mar|kan|kor)$/.test(langRaw) ? langRaw : "");

  // Sub-resource used by the Director's Cut master: join two media playlists.
  if (url.pathname.endsWith("/merge.m3u8")) {
    const u = url.searchParams.get("u") || "";
    const v = url.searchParams.get("v") || "";
    try {
      // SECURITY: reject non-public hosts; refuse redirects (fetchTimed).
      assertPublicUrl(u);
      assertPublicUrl(v);
      const expected = await mergeSignature(u, v);
      if (expected && url.searchParams.get("sig") !== expected) {
        throw new Error("bad signature");
      }
      const [ra, rb] = await Promise.all([
        fetchTimed(u, { headers: { "User-Agent": UA } }),
        fetchTimed(v, { headers: { "User-Agent": UA } }),
      ]);
      if (!ra.ok || !rb.ok) {
        return new Response(JSON.stringify({ error: "merge fetch failed" }), { status: 502, headers: { "Content-Type": "application/json" } });
      }
      const [ta, tb] = await Promise.all([ra.text(), rb.text()]);
      const body = mergeMedia(ta, ra.url || u, tb, rb.url || v);
      return new Response(body, { status: 200, headers: M3U8_HEADERS });
    } catch (_) {
      return new Response(JSON.stringify({ error: "merge error" }), { status: 502, headers: { "Content-Type": "application/json" } });
    }
  }

  if (!PROVIDERS[site] || !slug || !/^[a-z0-9]/.test(slug)) {
    return new Response(JSON.stringify({ error: "bad request" }), { status: 400, headers: { "Content-Type": "application/json" } });
  }
  const isMovie = mode === "movie";

  // Director's Cut: part 1 is source ep 1; parts 2..13 are source
  // episodes (2N-2, 2N-1). The old 2N-1/2N mapping ran past the season.
  const isDc = url.searchParams.get("dc") === "1" && !isMovie;
  if (isDc) {
    const m = /(\d+)x(\d+)/.exec(ep);
    const season = m ? parseInt(m[1], 10) : 1;
    const part = m ? parseInt(m[2], 10) : 1;
    const first = part === 1 ? 1 : part * 2 - 2;
    const second = part === 1 ? 0 : part * 2 - 1;
    try {
      const [srcA, srcB] = await Promise.all([
        resolveMaster(site, slug, season + "x" + first, false),
        second > 0
          ? resolveMaster(site, slug, season + "x" + second, false)
          : Promise.resolve(null),
      ]);
      if (!srcA) {
        return new Response(JSON.stringify({ error: "stream unavailable" }), { status: 502, headers: { "Content-Type": "application/json" } });
      }
      const masterA = await (await fetch(srcA, { headers: { "User-Agent": UA, "Referer": new URL(srcA).origin } })).text();
      if (!srcB) {
        return new Response(rewriteMaster(masterA, new URL(srcA).origin, langCode), { status: 200, headers: M3U8_HEADERS });
      }
      const masterB = await (await fetch(srcB, { headers: { "User-Agent": UA, "Referer": new URL(srcB).origin } })).text();
      const projectUrl = Deno.env.get("SUPABASE_URL") || url.origin.replace(/^http:/, "https:");
      const mergeBase = projectUrl.replace(/\/$/, "") + "/functions/v1/stream-resolve/merge.m3u8";
      const combined = await buildDcMaster(masterA, new URL(srcA).origin, masterB, new URL(srcB).origin, mergeBase);
      return new Response(rewriteMaster(combined, new URL(srcA).origin, langCode), { status: 200, headers: M3U8_HEADERS });
    } catch (_) {
      return new Response(JSON.stringify({ error: "director cut error" }), { status: 502, headers: { "Content-Type": "application/json" } });
    }
  }

  let src = null;
  try { src = await resolveMaster(site, slug, ep, isMovie); } catch (_) { src = null; }
  if (!src) {
    return new Response(JSON.stringify({ error: "stream unavailable" }), { status: 502, headers: { "Content-Type": "application/json" } });
  }
  try {
    const mr = await fetch(src, { headers: { "User-Agent": UA, "Referer": new URL(src).origin } });
    if (!mr.ok) return new Response(JSON.stringify({ error: "manifest fetch failed" }), { status: 502, headers: { "Content-Type": "application/json" } });
    const mt = await mr.text();
    const body = rewriteMaster(mt, new URL(src).origin, langCode);
    return new Response(body, { status: 200, headers: M3U8_HEADERS });
  } catch (_) {
    return new Response(JSON.stringify({ error: "manifest error" }), { status: 502, headers: { "Content-Type": "application/json" } });
  }
});
