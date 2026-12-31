import { macResolve } from "./relay.js";
import { known, remember } from "./short-cache.js";
import { productPhoto } from "../public/model.js";
const cache = new Map();
export function productLink(raw) {
  let u;
  try {
    u = new URL(raw);
  } catch {
    return null;
  }
  if (u.protocol !== "https:" || u.username || u.password || u.port)
    return null;
  if (
    /^(?:m\.)?market\.yandex\.ru$/.test(u.hostname) &&
    /^\/(?:card\/|product--|product\/|cc\/|offer\/|pr\/)/i.test(u.pathname)
  ) {
    u.hostname = "market.yandex.ru";
    u.hash = "";
    for (const k of [...u.searchParams.keys()])
      if (
        !["sku", "offerid", "uniqueid", "businessid", "cpa"].includes(
          k.toLowerCase(),
        )
      )
        u.searchParams.delete(k);
    return ["yandex", u.href];
  }
  if (/^(?:www\.|m\.)?avito\.ru$/.test(u.hostname)) {
    const id = u.pathname.match(/(?:_|^\/|^\/items?\/)(\d{6,13})\/?$/i)?.[1];
    if (id) return ["avito", id];
  }
  if (/^(www\.|m\.)?ozon\.ru$/.test(u.hostname)) {
    const id = u.pathname.match(/^\/product\/(?:[^/]*-)?(\d{5,14})\/?$/i)?.[1];
    if (id) return ["ozon", id];
    if (/^\/(?:t|s)\/[a-z0-9_-]{2,150}\/?$/i.test(u.pathname))
      return ["ozon", "https://ozon.ru" + u.pathname.replace(/\/$/, "")];
  }
  if (/^(www\.|m\.)?(wildberries|wb)\.ru$/.test(u.hostname)) {
    const id = u.pathname.match(/^\/catalog\/(\d{4,14})(?:\/|$)/)?.[1];
    if (id) return ["wildberries", id];
  }
  return null;
}
export function normalize(json) {
  const data = json.data || json.result || json;
  const p = data.product || data.listing || data;
  const name = String(p.title || p.name || "")
    .trim()
    .slice(0, 90);
  const n = Number(
    String(
      p.price?.value ?? p.price?.current ?? p.price ?? p.current_price ?? "",
    )
      .replace(/[\s₽]/g, "")
      .replace(",", "."),
  );
  const price = n >= 1 && n <= 1e8 ? Math.round(n) : null;
  const candidates = [
    p.photos,
    p.images,
    p.photo_urls,
    p.image_urls,
    p.image,
    p.photo,
    p.main_image,
    p.thumbnail,
  ].flat(2);
  const photo = candidates
    .map((v) =>
      productPhoto(
        typeof v === "string" ? v : v?.url || v?.src || v?.original || v?.big,
      ),
    )
    .find(Boolean);
  return {
    name,
    price,
    photo,
    reason: price
      ? undefined
      : p.available === false
        ? "unavailable"
        : "missing",
  };
}
export async function resolveOzon(raw) {
  let current = productLink(raw);
  const seen = new Set(),
    signal = AbortSignal.timeout(8500);
  try {
    for (let i = 0; i < 5 && current?.[0] === "ozon"; i++) {
      const target = current[1];
      if (/^\d+$/.test(target)) return target;
      if (seen.has(target) || i === 4) break;
      seen.add(target);
      const r = await fetch(target, { redirect: "manual", signal });
      const location = r.headers.get("location");
      await r.body?.cancel();
      if (!location || r.status < 300 || r.status >= 400) break;
      current = productLink(new URL(location, target).href);
    }
  } catch {}
  return null;
}
export async function lookup(raw) {
  const parts = productLink(raw);
  if (!parts || !process.env.APISH_KEY) return { reason: "fallback" };
  const [shop, valueOrUrl] = parts;
  let id = valueOrUrl;
  if (shop === "ozon" && valueOrUrl.startsWith("https://")) {
    id = await known(valueOrUrl);
    if (!id) {
      id = (await resolveOzon(raw)) || (await macResolve(valueOrUrl));
      if (id) await remember(valueOrUrl, id).catch(() => {});
    }
  }
  if (!id) return { reason: "shortlink" };
  const key = shop + ":" + id;
  const hit = cache.get(key);
  if (hit?.expires > Date.now()) return hit.value;
  const value = (async () => {
    try {
      const r = await fetch(
        shop === "yandex"
          ? "https://api.api.sh/web/v1/product?country=ru&url=" +
              encodeURIComponent(id)
          : "https://api.api.sh/" +
              shop +
              (shop === "avito" ? "/v1/listing?id=" : "/v1/product?id=") +
              encodeURIComponent(id),
        {
          headers: { "x-api-key": process.env.APISH_KEY },
          redirect: "error",
          signal: AbortSignal.timeout(45000),
        },
      );
      if (!r.ok)
        return {
          reason:
            {
              401: "key",
              402: "quota",
              403: "key",
              404: "notfound",
              429: "quota",
            }[r.status] || "network",
        };
      const json = await r.json();
      if (json.success === false) return { reason: "network" };
      if (
        shop === "yandex" &&
        (!json.product ||
          (json.product.currency && json.product.currency !== "RUB"))
      )
        return { reason: "fallback" };
      const result = normalize(json);
      if (shop === "avito" && (json.closed === true || json.is_closed === true))
        return { ...result, price: null, reason: "closed" };
      return result;
    } catch {
      return { reason: "network" };
    }
  })();
  if (cache.size >= 500) cache.delete(cache.keys().next().value);
  cache.set(key, { value, expires: Date.now() + 300000 });
  const result = await value;
  if (!result.price) cache.delete(key);
  return result;
}
