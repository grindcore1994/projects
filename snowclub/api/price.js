import { productPhoto } from "../public/model.js";
const valid = (u) =>
  u.protocol === "https:" &&
  !u.port &&
  !u.username &&
  !u.password &&
  /(^|\.)(ozon\.ru|wildberries\.ru|wb\.ru|market\.yandex\.ru)$/.test(
    u.hostname,
  );
function amount(value) {
  const n = Number(
    String(value)
      .replace(/\s|&nbsp;|₽/g, "")
      .replace(",", "."),
  );
  return n >= 1 && n <= 1e8 ? Math.round(n) : null;
}
function extract(html) {
  let meta = {};
  for (const [tag] of html.matchAll(/<meta\s[^>]+>/gi)) {
    let attrs = Object.fromEntries(
      [...tag.matchAll(/([\w-]+)\s*=\s*(["'])(.*?)\2/gs)].map((m) => [
        m[1].toLowerCase(),
        m[3],
      ]),
    );
    meta[attrs.property || attrs.itemprop] = attrs.content;
  }
  const name = meta["og:title"] || html.match(/<title>([^<]+)/i)?.[1];
  for (const [, raw] of html.matchAll(
    /<script[^>]*type=["']application\/ld\+json["'][^>]*>([\s\S]*?)<\/script>/gi,
  )) {
    try {
      const data = JSON.parse(raw);
      for (const p of [data["@graph"] || data].flat()) {
        if (![p["@type"]].flat().includes("Product")) continue;
        const prices = [
          ...new Set(
            [p.offers]
              .flat()
              .filter(
                (o) => o && (!o.priceCurrency || o.priceCurrency === "RUB"),
              )
              .map((o) => amount(o.price ?? o.priceSpecification?.price))
              .filter(Boolean),
          ),
        ];
        if (prices.length === 1)
          return {
            name: p.name || name,
            price: prices[0],
            photo: productPhoto(
              [p.image].flat()[0]?.url ||
                [p.image].flat()[0] ||
                meta["og:image"],
            ),
          };
      }
    } catch {}
  }
  let price = amount(meta["product:price:amount"] || meta.price);
  if (
    price &&
    (!meta["product:price:currency"] ||
      meta["product:price:currency"] === "RUB")
  )
    return { name, price, photo: productPhoto(meta["og:image"]) };
  return { reason: "missing" };
}
export default async function handler(req, res) {
  res.setHeader("Cache-Control", "no-store");
  const fail = (reason) => res.json({ reason });
  try {
    let u = new URL(req.query.url);
    const signal = AbortSignal.timeout(7500),
      seen = new Set(),
      cookies = new Map();
    for (let i = 0; i < 5; i++) {
      if (!valid(u)) return fail("unsupported");
      if (seen.has(u.href)) return fail("redirect");
      seen.add(u.href);
      const r = await fetch(u, {
        redirect: "manual",
        signal,
        headers: { cookie: cookies.get(u.origin) || "" },
      });
      if ([401, 403, 429].includes(r.status)) return fail("blocked");
      if (r.status >= 300 && r.status < 400 && r.headers.has("location")) {
        const values = r.headers.getSetCookie?.() || [];
        if (values.length)
          cookies.set(u.origin, values.map((s) => s.split(";")[0]).join("; "));
        u = new URL(r.headers.get("location"), u);
        continue;
      }
      if (!r.ok) return fail(r.status === 404 ? "notfound" : "network");
      let s = "",
        decoder = new TextDecoder();
      for await (const b of r.body) {
        s += decoder.decode(b, { stream: true });
        if (s.length > 2000000) break;
      }
      if (/<title>[^<]*(captcha|доступ ограничен)/i.test(s))
        return fail("blocked");
      const data = extract(s);
      return res.json({
        ...data,
        name:
          typeof data.name === "string" ? data.name.slice(0, 90) : undefined,
      });
    }
    return fail("redirect");
  } catch {
    return fail("network");
  }
}
