import { createHmac } from "node:crypto";
export default async function handler(req, res) {
  const token = process.env.BOT_TOKEN;
  if (
    !token ||
    req.headers["x-telegram-bot-api-secret-token"] !==
      createHmac("sha256", token).update("webhook").digest("hex")
  )
    return res.status(403).end();
  const m = req.body.message;
  if (m?.chat.type !== "private" || !m.text?.startsWith("/start"))
    return res.json({ ok: true });
  return res.json({
    method: "sendMessage",
    chat_id: m.chat.id,
    text: "Добро пожаловать в общую таверну! Здесь все, кто открыл вишлист в боте, видят участников и их желания. Сердечко означает, что подарок занят. Имя дарителя скрыто.",
    reply_markup: {
      inline_keyboard: [
        [
          {
            text: "Открыть общий вишлист",
            web_app: {
              url: "https://" + process.env.VERCEL_PROJECT_PRODUCTION_URL + "/",
            },
          },
        ],
      ],
    },
  });
}
