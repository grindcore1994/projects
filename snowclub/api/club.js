import { lookup } from "../lib/market.js";
import { put, get, BlobPreconditionFailedError } from "@vercel/blob";
import { createHmac, timingSafeEqual } from "node:crypto";
import { view, update } from "../public/model.js";
const mac = (k, v) => createHmac("sha256", k).update(v).digest();
export default async function handler(req, res) {
  res.setHeader("Cache-Control", "private,no-store");
  if (req.method !== "POST" || !process.env.BOT_TOKEN)
    return res.status(503).json({ error: "Бот пока не подключён" });
  const { init, action } = req.body,
    p = new URLSearchParams(init),
    signature = Buffer.from(p.get("hash") || "", "hex");
  p.delete("hash");
  p.sort();
  const key = mac("WebAppData", process.env.BOT_TOKEN),
    sign = mac(key, Array.from(p, ([k, v]) => k + "=" + v).join("\n"));
  if (
    signature.length !== 32 ||
    !timingSafeEqual(signature, sign) ||
    Math.abs(Date.now() / 1000 - Number(p.get("auth_date"))) > 86400
  )
    return res
      .status(401)
      .json({ error: "Открой приложение заново в Telegram" });
  if (action === "product") return res.json(await lookup(req.body.url));
  const user = JSON.parse(p.get("user")),
    me = mac(key, String(user.id)).toString("hex").slice(0, 24);
  const path = "tavern/shared-v1.json";
  for (let attempt = 0; attempt < 4; attempt++)
    try {
      const file = await get(path, {
        access: "private",
        useCache: false,
        headers: { "accept-encoding": "identity", "cache-control": "no-cache" },
      });
      if (!file)
        return res
          .status(503)
          .json({
            error: "Общий список временно недоступен. Попробуй ещё раз.",
          });
      const db = await new Response(file.stream).json();
      let exists = db.users.some((u) => u.id === me);
      if (!exists)
        db.users.push({
          name: user.first_name.slice(0, 50),
          username: user.username || "",
          id: me,
          face: db.users.length % 8,
        });
      try {
        update(db, me, req.body);
      } catch (e) {
        return res.status(400).json({
          error:
            e instanceof TypeError
              ? "Проверь ссылку и поля желания"
              : e.message,
        });
      }
      if (!exists || action !== "read")
        await put(path, JSON.stringify(db), {
          access: "private",
          addRandomSuffix: false,
          allowOverwrite: true,
          ifMatch: file?.blob.etag,
          contentType: "application/json",
        });
      return res.json({
        ...view(db, me),
        room: "shared",
        bot: process.env.BOT_NAME,
      });
    } catch (e) {
      const conflict =
        e instanceof BlobPreconditionFailedError ||
        /precondition failed|etag mismatch|already exists/i.test(e.message);
      if (conflict && attempt < 3) {
        await new Promise((r) =>
          setTimeout(r, 100 * (attempt + 1) + Math.random() * 150),
        );
        continue;
      }
      console.error(
        "club-write",
        action,
        conflict ? "conflict" : e.constructor.name,
      );
      return res.status(conflict ? 409 : 503).json({
        error: conflict
          ? "Список изменился одновременно. Повтори сохранение, поля остались на месте."
          : "Хранилище временно недоступно. Попробуй сохранить ещё раз.",
      });
    }
}
