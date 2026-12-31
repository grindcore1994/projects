import { awards, tiers, earned, title } from "./awards.js";
import { update, view, productPhoto } from "./model.js?v=inn3";
const $ = (s) => document.querySelector(s),
  dlg = $("dialog"),
  tg = window.Telegram?.WebApp,
  init = tg?.initData,
  demo = !init;
const esc = (s) =>
  String(s ?? "")
    .replaceAll("&", "&amp;")
    .replaceAll("<", "&lt;")
    .replaceAll(">", "&gt;")
    .replaceAll('"', "&quot;");
const icon = (s) => '<i data-lucide="' + s + '"></i>',
  icons = () => lucide.createIcons(),
  money = (n) => n.toLocaleString("ru-RU") + " ₽";
if (!demo) localStorage.removeItem("room");
let db,
  state,
  page = 0,
  friend = "",
  budget = 0,
  sort = 0,
  timer,
  busy = false;
const art = [
    "headphone",
    "camera_with_flash",
    "scarf",
    "video_game",
    "hot_beverage",
    "running_shoe",
    "musical_keyboard",
    "wrapped_gift",
  ],
  colors = [
    "#dfecee",
    "#f7e4d5",
    "#ebe6f6",
    "#e4ebda",
    "#f6e4db",
    "#e0ebfb",
    "#faefd4",
    "#e2eee7",
  ];
const users = ["Коля", "Аня", "Миша", "Лиза", "Саша", "Дима"].map(
  (name, i) => ({
    name,
    id: String(i),
    username: ["kolya", "annasky", "mishka", "liza", "sashka", "dimka"][i],
    face: i,
  }),
);
const gifts = [
  ["Наушники Marshall", 8990, 1, "Ozon"],
  ["Камера Instax Mini 12", 11290, 2, "Ozon"],
  ["Шерстяной шарф", 2490, 3, "Wildberries"],
  ["Геймпад DualSense", 6990, 4, "Ozon"],
  ["Чашка для капучино", 1250, 5, "Wildberries"],
  ["Кроссовки New Balance", 9490, 1, "Ozon"],
  ["MIDI-клавиатура", 7750, 0, "Ozon"],
  ["Сюрприз от друзей", 3000, 3, ""],
].map(([name, price, owner, shop], i) => ({
  id: "x" + i,
  name,
  price,
  owner: String(owner),
  art: i,
  by: i === 2 ? "2" : i === 6 ? "1" : null,
  bought: i === 6,
  url: shop
    ? (shop === "Ozon"
        ? "https://www.ozon.ru/search/?text="
        : "https://www.wildberries.ru/catalog/0/search.aspx?search=") +
      encodeURIComponent(name)
    : "",
}));
const person = (id) => state.users.find((u) => u.id === id),
  avatar = (u) =>
    `<span aria-hidden="true" class="avatar" style="background-position:${((u.face % 4) * 100) / 3}% ${Math.floor(u.face / 4) * 100}%"></span>`,
  profile = (u) =>
    `<div class="profile">${avatar(u)}<div><b>${esc(u.name)}</b><small>${u.username ? "@" + esc(u.username) : "Участник"}</small></div></div>`;
function toast(msg) {
  clearTimeout(timer);
  $("aside").textContent = msg;
  $("aside").className = "show";
  timer = setTimeout(() => ($("aside").className = ""), 2800);
}
function modal(html) {
  clearTimeout(timer);
  $("aside").className = "";
  dlg.scrollTop = 0;
  dlg.innerHTML =
    '<button aria-label="Закрыть" class="close" data-a="close">' +
    icon("x") +
    "</button>" +
    html;
  icons();
  dlg.showModal();
}
function btn(a, s, cls = "primary") {
  return `<button type="button" class="${cls}" data-a="${a}">${s}</button>`;
}
async function sync(action = "read", id, item) {
  if (busy) return false;
  busy = true;
  try {
    if (demo) {
      db = JSON.parse(localStorage.snowDemo || "null") || { users, gifts };
      update(db, "0", { action, id, item });
      state = view(db, "0");
      localStorage.snowDemo = JSON.stringify(db);
    } else {
      let r = await fetch("/api/club", {
          method: "POST",
          headers: { "Content-Type": "application/json" },
          body: JSON.stringify({ action, id, item, init }),
        }),
        j = await r.json();
      if (!r.ok) throw Error(j.error);
      state = j;
    }
    if (action !== "read") dlg.close();
    render();
    return true;
  } catch (e) {
    if (!state)
      $("main").innerHTML =
        '<div class="empty">' +
        esc(e.message) +
        btn("retry", "Повторить") +
        "</div>";
    else if (dlg.open)
      (dlg.querySelector(".error")?.remove(),
        dlg.insertAdjacentHTML(
          "beforeend",
          '<p class="error">' + esc(e.message) + "</p>",
        ));
    else toast(e.message);
    return false;
  } finally {
    busy = false;
  }
}
function heart(g) {
  if (g.owner === state.me && !g.taken) return "";
  const locked = g.bought || (g.taken && !g.mine);
  const label = g.bought
    ? "Подарок куплен"
    : locked
      ? "Подарок уже забронирован"
      : g.mine
        ? "Снять бронь"
        : "Забронировать";
  return `<button type="button" class="heart ${g.taken ? "taken" : ""}" data-a="heart:${g.id}" aria-label="${label} · ${esc(g.name)}" title="${label}" aria-pressed="${!!g.mine}" ${locked ? "disabled" : ""}>${icon("heart")}</button>`;
}
function pic(g) {
  let i =
    g.art ??
    (g.name.match(/науш/i)
      ? 0
      : g.name.match(/камер|фото/i)
        ? 1
        : g.name.match(/шарф/i)
          ? 2
          : g.name.match(/геймпад/i)
            ? 3
            : g.name.match(/чаш|кофе/i)
              ? 4
              : g.name.match(/кросс/i)
                ? 5
                : 7);
  const photo = productPhoto(g.photo);
  if (!photo)
    return `<div class="pic relic" style="background-position:${((i % 4) * 100) / 3}% ${Math.floor(i / 4) * 100}%"></div>`;
  return `<div class="pic" style="background:${photo ? "white" : colors[i]}"><img class="${photo ? "product-photo" : ""}" src="${esc(photo || art[i] + ".png")}" data-alt="${art[i]}.png" referrerpolicy="no-referrer" alt=""></div>`;
}
function card(g) {
  let u = person(g.owner),
    host = g.url ? new URL(g.url).hostname : "";
  return `<article class="card"><button class="open-gift" data-a="gift:${g.id}" aria-label="Открыть · ${esc(g.name)}">${pic(g)}<div class="info"><h3>${esc(g.name)}</h3><div class="price">${money(g.price)}</div><div class="row by">${avatar(u)}${esc(u.name)}<small>${g.mine ? (g.bought ? "Куплено" : "Моя бронь") : g.taken ? "Занято" : /(^|\.)avito\.ru$/.test(host) ? "Авито" : /(^|\.)market\.yandex\.ru$/.test(host) ? "Маркет" : host.includes("ozon.ru") ? "Ozon" : host.includes("wildberries.ru") ? "Wildberries" : ""}</small></div></div></button>${heart(g)}</article>`;
}
function medal(a) {
  return `<span class="medal tier${a[3]}">${icon(a[4])}</span>`;
}
function statusLabel(u) {
  const a = title(u);
  return a
    ? `<span class="title tier${a[3]}">${a[0]}</span>`
    : '<span class="title">Новичок</span>';
}
function prizeRow(a, u) {
  const [name, stat, goal, tier, , hint] = a,
    score = Math.min(goal, u[stat]),
    done = score === goal;
  return `<button class="prize tier${tier} ${done ? "won" : ""}" data-a="prize:${awards.indexOf(a)}">${medal(a)}<div class="desc"><strong>${name}</strong><small>${hint}</small><progress value="${score}" max="${goal}"></progress></div><div class="count">${done ? icon("circle-check") : score + " / " + goal}</div></button>`;
}
function scoreboard(me, all) {
  const total = earned(me).length;
  return `<section class="guild"><div class="guild-head"><div class="row">${avatar(me)}<div><small>МОЙ ТИТУЛ</small><h2>${statusLabel(me)}</h2></div></div><div class="score">${me.points} б.</div></div><div class="guild-foot"><span>Желания <b>+${me.wishes * 5}</b></span><span>Покупки <b>+${me.spend}</b></span>${btn("rules", icon("circle-help") + "Правила", "")}</div></section>
 <div class="league"><section><h2>Рейтинг Санты</h2><div class="players">${[
   ...all,
 ]
   .sort((a, b) => b.points - a.points)
   .map(
     (u, i) =>
       `<div class="player ${u.id === me.id ? "self" : ""}"><small>${i + 1}</small>${avatar(u)}<div><b>${esc(u.name)}${u.id === me.id ? " · ты" : ""}</b>${statusLabel(u)}</div><strong>${u.points} б.</strong></div>`,
   )
   .join("")}</div></section>
 <section><h2>Достижения <span>${total} / ${awards.length}</span></h2>${[
   "Мои желания",
   "Подарки друзьям",
   "Баллы за покупки",
 ]
   .map(
     (label, i) =>
       `<h3 class="category">${label}</h3><div class="achievements">${awards
         .slice([0, 4, 8][i], [4, 8, 11][i])
         .map((a) => prizeRow(a, me))
         .join("")}</div>`,
   )
   .join("")}</section></div>`;
}
function awardWindow(a, unlock = false) {
  const u = person(state.me),
    [name, stat, goal, tier, , hint] = a,
    done = u[stat] >= goal;
  modal(
    `<div class="reward tier${tier} ${unlock ? "reveal" : ""}"><div class="emblem">${medal(a)}</div><strong>${unlock ? "Достижение получено" : done ? "Уже получено" : "Достижение"} · ${tiers[tier]}</strong><h2>${name}</h2><p>${hint}</p><progress max="${goal}" value="${Math.min(goal, u[stat])}"></progress><p>${done ? "Выполнено" : Math.min(goal, u[stat]) + " из " + goal}</p></div>${btn("close", unlock ? "Здорово!" : "Понятно")}${unlock ? btn("collection", "Все достижения", "soft") : ""}`,
  );
}
function celebrate(before) {
  let won = earned(person(state.me))
    .filter((a) => !before.includes(a))
    .sort((a, b) => b[3] - a[3]);
  if (!won.length) return false;
  awardWindow(won[0], true);
  if (won.length > 1)
    dlg.querySelector(".reward").insertAdjacentHTML(
      "beforeend",
      "<p>Также получено · " +
        won
          .slice(1)
          .map((a) => a[0])
          .join(" · ") +
        "</p>",
    );
  return true;
}

function render() {
  const me = person(state.me),
    days = Math.ceil((new Date(2027, 0, 1) - Date.now()) / 86400000),
    all = state.users;
  $("header").innerHTML =
    `<button class="logo" data-a="page:0">${icon("snowflake")}Снежок</button><nav>${["Подарки", "Мой список", "Мои брони", "Рейтинг"].map((s, i) => btn("page:" + i, icon(["gift", "list-checks", "heart", "trophy"][i]) + s, i === page ? "on" : "")).join("")}</nav><div class="row">${btn("add", icon("plus") + "Добавить")}${btn("profile", avatar(me), "")}</div>`;
  let list = state.gifts.filter((g) =>
    page === 1
      ? g.owner === me.id
      : page === 2
        ? g.mine
        : (!friend || g.owner === friend) &&
          (!budget || (g.price <= budget && !g.taken && g.owner !== me.id)),
  );
  if (sort || budget)
    list.sort((a, b) => (a.price - b.price) * (sort === 2 ? -1 : 1));
  $("main").innerHTML =
    (page === 0
      ? `<section class="hero"><small>${days > 0 ? "До нового года · " + days + " " + { one: "день", few: "дня", many: "дней" }[new Intl.PluralRules("ru").select(days)] : "С Новым годом!"}</small><h1>Новогодняя<br>таверна</h1>${btn("invite", icon("user-plus") + "Позвать друзей", "")}</section><div class="people">${btn("friend:", icon("users") + "Все", !friend ? "on" : "")}${all
          .filter((u) => u.id !== me.id)
          .map((u) =>
            btn(
              "friend:" + u.id,
              avatar(u) + esc(u.name),
              friend === u.id ? "on" : "",
            ),
          )
          .join(
            "",
          )}${btn("friend:" + me.id, avatar(me) + "Я", friend === me.id ? "on" : "")}</div>`
      : page === 1
        ? `<div class="person row">${profile(me)}${btn("invite", "Позвать друзей", "soft")}</div>`
        : "") +
    (page === 3
      ? scoreboard(me, all)
      : `<div class="row bar"><h2>${[friend ? "Желания" : "Все подарки", "Мой список", "Мои брони"][page]} <span>${list.length}</span></h2><div class="row">${page === 0 ? btn("budget", icon("wallet") + (budget ? money(budget) : "Бюджет"), budget ? "on" : "") : ""}<select aria-label="Сортировка">${["По умолчанию", "Сначала дешевле", "Сначала дороже"].map((s, i) => `<option value="${i}" ${sort === i ? "selected" : ""}>${s}</option>`).join("")}</select></div></div><div class="grid">${list.map(card).join("") || '<div class="empty">' + (budget ? "В этом бюджете свободных подарков нет" : page === 2 ? "Нажми на подарок друга и забронируй его" : page === 1 ? "Что хочешь получить на Новый год?" : "Список пока пуст") + btn(budget ? "reset" : page === 2 ? "page:0" : "add", budget ? "Сбросить бюджет" : page === 2 ? "К подаркам" : "Добавить желание", "soft") + "</div>"}</div>`) +
    `<footer>${demo ? "Демо · изменения сохраняются на этом устройстве" : "Здесь видны желания всех участников бота. Имя дарителя скрыто."}</footer>`;
  icons();
  if ($("select"))
    $("select").onchange = (e) => {
      sort = +e.target.value;
      render();
    };
}
function details(g) {
  modal(
    `${heart(g)}${pic(g)}<h2>${esc(g.name)}</h2><div class="price">${money(g.price)}</div>${profile(person(g.owner))}<p>${esc(g.note)}</p>${g.url ? `<a href="${esc(g.url)}" target="_blank" rel="noopener noreferrer">${icon("external-link")}${g.art != null ? "Найти в магазине" : "Открыть в магазине"}</a>` : ""}${g.mine ? (g.bought ? "<p>Подарок куплен</p>" : btn("buy:" + g.id, "Я купил подарок") + btn("release:" + g.id, "Снять бронь", "soft")) : g.taken ? "<p>Уже забронировали. Кто именно — сюрприз!</p>" : g.owner === state.me ? btn("remove:" + g.id, "Удалить желание", "soft") : "<p>Друзья увидят сердечко. Кто дарит, останется секретом.</p>" + btn("take:" + g.id, icon("heart") + "Забронировать")}`,
  );
}
function add() {
  modal(
    `<h2>Новое желание</h2>${demo ? "" : "<p>Желание увидят все, кто откроет вишлист в боте.</p>"}<form><label>Ссылка или текст с ценой<input name="url" type="url" placeholder="https://…" maxlength="1500"></label><div id="hint">Ozon, Wildberries, Авито или Яндекс Маркет. Можно вставить и артикул Ozon.</div><label>Название<input name="name" required maxlength="90" placeholder="Например, тёплый шарф"></label><label>Примерная цена, ₽<input name="price" type="number" min="1" max="100000000" required inputmode="numeric"></label><div id="estimate"></div><label>Пожелания<input name="note" maxlength="200" placeholder="Размер, цвет или модель"></label><button class="primary">Добавить в список</button></form>`,
  );
  let f = $("form"),
    t,
    h = $("#hint");
  const ranges = [
    [/airpods|эйрпод/i, 12000, 26000],
    [/наушник|naushnik|headphone/i, 2000, 10000],
    [/instax|инстакс/i, 9000, 16000],
    [/шарф|sharf/i, 1000, 3500],
    [/dual[s ]?ense|геймпад|gamepad/i, 4000, 9000],
    [/термос|термокруж|termos/i, 1000, 4000],
    [/кружк|чашк|kruzhk/i, 500, 2000],
    [/кроссов|krossov|sneaker/i, 4000, 12000],
    [/клавиатур|keyboard|klaviatur/i, 2500, 9000],
    [/свеч[аиу]|svecha/i, 500, 2000],
    [/плед|pled/i, 1500, 4000],
    [/худи|hudi|hoodie/i, 2500, 6500],
    [/рюкзак|ryukzak/i, 2000, 6500],
    [/книг|kniga/i, 500, 1800],
    [/мыш[ьк]|mouse/i, 1000, 5000],
    [/конструктор|lego/i, 1500, 8000],
    [/колонк|kolonka/i, 2500, 10000],
    [/пауэрбанк|powerbank/i, 1500, 4500],
    [/духи|парфюм/i, 3000, 12000],
  ];
  function estimate() {
    const box = $("#estimate");
    box.replaceChildren();
    if (f.elements.price.value) return;
    const match = ranges.find(([rule]) =>
      rule.test(f.elements.name.value || f.elements.url.value),
    );
    if (!match) return;
    const [, lo, hi] = match,
      mid = (lo + hi) / 2;
    box.textContent =
      "Оценка по категории: " +
      money(lo) +
      " – " +
      money(hi) +
      ". Это не цена магазина.";
    const button = document.createElement("button");
    button.type = "button";
    button.className = "soft";
    button.textContent = "Указать около " + money(mid);
    button.onclick = () => {
      f.elements.price.value = mid;
      box.replaceChildren();
    };
    box.append(button);
  }
  f.elements.name.oninput = f.elements.price.oninput = estimate;
  let photo = "",
    generation = 0;
  const preview = document.createElement("img");
  preview.className = "import-preview";
  preview.hidden = true;
  preview.referrerPolicy = "no-referrer";
  preview.alt = "Фото товара";
  h.before(preview);
  preview.onerror = () => {
    preview.hidden = true;
    photo = "";
  };
  let autoPrice = "",
    autoName = "";
  const source = f.elements.url,
    price = f.elements.price,
    name = f.elements.name;
  const box = document.createElement("details");
  box.innerHTML =
    '<summary>Вставить текст с ценой</summary><textarea rows="3" placeholder="Например, Кружка 350 мл — 1 290 ₽"></textarea><div class="choices"></div>';
  h.after(box);
  const area = box.querySelector("textarea"),
    choices = box.querySelector(".choices");
  function clearAuto() {
    generation++;
    photo = "";
    preview.hidden = true;
    preview.removeAttribute("src");
    clearTimeout(t);
    if (price.value === autoPrice) price.value = "";
    if (name.value === autoName) name.value = "";
    autoPrice = autoName = "";
    choices.replaceChildren();
  }
  function parseText(text) {
    clearAuto();
    const mobile = text.match(
      /(?:^|[\s«(<])(https?:\/\/)?((?:www\.|m\.)?ozon\.ru\/(?:t|s|product)\/[^\s<>"»]+)/i,
    );
    if (mobile) {
      source.value = "https://" + mobile[2].replace(/[.,;!)\]]+$/, "");
      lookup();
      return;
    }
    const url = text
      .match(/https?:\/\/[^\s<>"]+/i)?.[0]
      ?.replace(/[.,;)]+$/, "");
    if (url) source.value = url;
    if (
      url &&
      /^https:\/\/(?:www\.|m\.)?(?:avito|market\.yandex)\.ru\//i.test(url)
    ) {
      lookup();
      return;
    }
    const body = text.replace(/https?:\/\/\S+/gi, " ");
    const amounts = [
      ...new Set(
        [
          ...body.matchAll(
            /(?<![\d.,])(\d{1,3}(?:[^\S\r\n]\d{3})+|\d+)(?:[.,](\d{1,2}))?\s*(?:₽|руб(?:лей|ля|ль|\.)?(?![а-я])|RUB\b)/gi,
          ),
        ]
          .map((m) =>
            Math.round(Number(m[1].replace(/\s/g, "") + "." + (m[2] || 0))),
          )
          .filter((n) => n > 0 && n <= 1e8),
      ),
    ];
    const title =
      body
        .split(/[\r\n]/)
        .map((s) => s.trim())
        .find((s) => s.length > 2 && !/₽|руб|RUB/i.test(s)) ||
      body
        .replace(/\d[\d\s.,]*(?:₽|руб\.?|RUB).*/is, "")
        .trim()
        .replace(/[—–-]$/, "")
        .trim();
    if (!name.value && title) name.value = autoName = title.slice(0, 90);
    function choose(n) {
      price.value = autoPrice = String(n);
      h.textContent =
        "Цена из текста — " + money(n) + ". Проверь сумму перед сохранением.";
      choices.replaceChildren();
      estimate();
    }
    if (amounts.length === 1 && !price.value) choose(amounts[0]);
    else if (amounts.length) {
      h.textContent = "Выбери нужную цену из текста";
      box.open = true;
      for (const n of amounts.slice(0, 12)) {
        const b = document.createElement("button");
        b.type = "button";
        b.className = "soft";
        b.textContent = money(n);
        b.onclick = () => choose(n);
        choices.append(b);
      }
    } else if (url) lookup();
    else h.textContent = "Вставь сумму со знаком ₽ или словом «рублей».";
    estimate();
  }
  area.oninput = () => parseText(area.value);
  source.onpaste = (e) => {
    const text = e.clipboardData.getData("text/plain").trim();
    if (!/\s|₽|ozon\.ru\//i.test(text)) return;
    e.preventDefault();
    area.value = text;
    parseText(text);
  };
  source.oninput = () => {
    clearAuto();
    area.value = "";
    lookup();
  };
  function lookup() {
    estimate();
    let url = source.value;
    if (/^\d{5,14}$/.test(url)) {
      clearTimeout(t);
      t = setTimeout(() => {
        if (source.value === url) {
          source.value = "https://www.ozon.ru/product/" + url + "/";
          lookup();
        }
      }, 700);
      return;
    }
    if (!url || !source.validity.valid) {
      h.textContent = "Вставь ссылку на товар или текст с ценой";
      return;
    }
    h.textContent = "Загружаю карточку товара…";
    const version = ++generation;
    t = setTimeout(async () => {
      const oldText = area.value;
      let j = demo
        ? { reason: "fallback" }
        : await fetch("/api/club", {
            method: "POST",
            headers: { "Content-Type": "application/json" },
            body: JSON.stringify({ init, action: "product", url }),
          })
            .then((r) => r.json())
            .catch(() => ({ reason: "network" }));
      if (demo && /^https:\/\/(?:www\.|m\.)?avito\.ru\//i.test(url))
        j = { reason: "telegram" };
      if (j.reason === "fallback")
        j = await fetch("/api/price?url=" + encodeURIComponent(url))
          .then((r) => r.json())
          .catch(() => ({ reason: "network" }));
      if (
        version !== generation ||
        !f.isConnected ||
        source.value !== url ||
        oldText !== area.value
      )
        return;
      photo = productPhoto(j.photo) || "";
      if (photo) {
        preview.src = photo;
        preview.hidden = false;
      }
      if (j.price && !price.value) price.value = autoPrice = String(j.price);
      if (j.name && !name.value) name.value = autoName = j.name;
      h.textContent = j.price
        ? "В магазине — " + money(j.price) + ". Проверь цену перед сохранением."
        : ({
            shortlink:
              "Не удалось раскрыть короткую ссылку Ozon. Вставь артикул Ozon или полную ссылку на товар.",
            unavailable: "Товара нет в наличии, магазин не указал цену.",
            telegram: "Для загрузки с Авито открой вишлист в Telegram.",
            closed: "Объявление на Авито закрыто.",
            key: "Сервис карточек не принял ключ.",
            quota: "Лимит сервиса карточек исчерпан. Попробуй позже.",
            blocked: "Магазин ограничил доступ к карточке.",
            redirect: "Магазин перенаправляет запрос по кругу.",
            unsupported: "Этот магазин пока не поддерживается.",
            network: "Не удалось связаться с магазином.",
            notfound: "Карточка не найдена.",
          }[j.reason] || "На странице нет однозначной цены.") +
          " Вставь текст с ценой или укажи сумму вручную.";
      box.open = !j.price;
      estimate();
    }, 450);
  }
  f.onsubmit = async (e) => {
    e.preventDefault();
    let item = Object.fromEntries(new FormData(f));
    item.photo = photo;
    item.price = +item.price;
    const before = earned(person(state.me));
    if (await sync("add", null, item)) {
      page = 1;
      render();
      if (!celebrate(before)) toast("Желание добавлено · +5 баллов");
    }
  };
}
function pick() {
  modal(
    `<h2>Сколько хочешь потратить?</h2><p>Покажем свободные подарки друзей в пределах суммы. Расчётный курс — 1 $ ≈ 90 ₽.</p><form><div class="row"><input aria-label="Сумма" type="number" required min="1" max="100000000" value="${budget || 5000}"><select aria-label="Валюта"><option value="1">₽</option><option value="90">$</option></select></div><div class="row">${[2000, 5000, 10000].map((n) => btn("amount:" + n, money(n), "soft")).join("")}</div><button class="primary">Подобрать подарки</button>${btn("reset", "Без ограничений", "soft")}</form>`,
  );
  $("form").onsubmit = (e) => {
    e.preventDefault();
    budget = +$("dialog input").value * +$("dialog select").value;
    sort = 1;
    dlg.close();
    render();
  };
}
document.onclick = async (e) => {
  const b = e.target.closest("[data-a]");
  if (!b) return;
  let [a, id] = b.dataset.a.split(":"),
    g = state?.gifts.find((x) => x.id === id);
  if (a === "heart") {
    if (!g || g.owner === state.me || g.bought || (g.taken && !g.mine) || busy)
      return;
    a = g.mine ? "release" : "take";
    b.setAttribute("aria-busy", "true");
  }
  if (a === "page") {
    page = +id;
    friend = "";
    budget = sort = 0;
    render();
    scrollTo(0, 0);
  }
  if (a === "close") dlg.close();
  if (a === "friend") {
    friend = id;
    render();
    $(".people .on").scrollIntoView({ block: "nearest", inline: "nearest" });
  }
  if (a === "add") add();
  if (a === "prize") awardWindow(awards[Number(id)]);
  if (a === "collection") {
    dlg.close();
    page = 3;
    render();
    scrollTo(0, 0);
  }
  if (a === "rules")
    modal(
      '<h2>Правила рейтинга</h2><p>Каждое желание в твоём списке приносит 5 баллов. При удалении эти баллы снимаются. Открытые достижения остаются.</p><p>За каждые 100 ₽ купленного подарка начисляется 1 балл с округлением вверх. Бронь сама по себе баллов не даёт.</p><p>Титул определяется самым редким достижением. При равной редкости выбирается награда с наибольшим порогом.</p><div class="rarities">' +
        tiers
          .map((t, i) => '<span class="title tier' + i + '">' + t + "</span>")
          .join("") +
        "</div>" +
        btn("close", "Понятно"),
    );
  if (a === "gift") details(g);
  if (a === "budget") pick();
  if (a === "amount") {
    $("dialog input").value = id;
    $("dialog select").value = 1;
  }
  if (a === "reset") {
    budget = sort = 0;
    dlg.close();
    render();
  }
  if (a === "portrait") {
    if (await sync("portrait", null, { face: Number(id) }))
      toast("Портрет обновлён");
    return;
  }
  if (a === "profile")
    modal(
      "<h2>Мой профиль</h2><p></p>" +
        profile(person(state.me)) +
        "<p>" +
        person(state.me).points +
        " баллов Санты</p>" +
        '<h3>Выбери портрет</h3><div class="portraits">' +
        Array.from(
          { length: 8 },
          (_, face) =>
            `<button aria-label="Портрет ${face + 1}" aria-pressed="${face === person(state.me).face}" data-a="portrait:${face}">${avatar({ face })}</button>`,
        ).join("") +
        "</div>" +
        btn("collection", "Мои достижения", "soft") +
        btn("invite", "Позвать друзей") +
        (demo
          ? '<p>В демо используются вымышленные профили.</p><a href="https://t.me/podarkovoz_bot">Открыть в Telegram</a>'
          : "<p>Твой профиль и желания видны всем участникам бота.</p>"),
    );
  if (a === "invite") {
    if (demo)
      return modal(
        '<h2>Позвать друзей</h2><p>В браузере открыт личный деморежим. Открой общую таверну в Telegram, чтобы увидеть желания всех участников.</p><a href="https://t.me/podarkovoz_bot?start=new">Открыть бота</a>',
      );
    let url = "https://t.me/" + state.bot + "?start=tavern";
    tg.openTelegramLink(
      "https://t.me/share/url?url=" +
        encodeURIComponent(url) +
        "&text=" +
        encodeURIComponent("Добавь желания в наш новогодний вишлист!"),
    );
  }
  if (a === "retry") {
    dlg.close();
    page = 0;
    friend = "";
    await sync();
  }
  if (a === "remove" || a === "buy")
    modal(
      "<h2>" +
        (a === "buy" ? "Подарок уже куплен?" : "Удалить желание?") +
        "</h2><p>" +
        esc(g.name) +
        " · " +
        money(g.price) +
        "</p>" +
        btn("ok" + a + ":" + id, a === "buy" ? "Да, купил" : "Удалить") +
        btn("close", "Отмена", "soft"),
    );
  const previous = a === "okbuy" ? earned(person(state.me)) : [];
  if (
    ["take", "release", "okbuy", "okremove"].includes(a) &&
    (await sync(a.replace("ok", ""), id))
  ) {
    tg?.HapticFeedback?.notificationOccurred("success");
    if (a === "okbuy") {
      if (!celebrate(previous))
        toast("Подарок куплен · +" + Math.ceil(g.price / 100) + " б.");
    } else
      toast(
        {
          take: "Подарок забронирован",
          release: "Бронь снята",
          okremove: "Желание удалено",
        }[a],
      );
  }
  b.removeAttribute("aria-busy");
};
if (!demo) {
  tg.ready();
  if (tg.isVersionAtLeast?.("6.9")) {
    tg.setHeaderColor("#191311");
    tg.setBackgroundColor("#191311");
  }
  tg.expand();
  setInterval(() => {
    if (!document.hidden && !dlg.open && !busy && !$("select:focus")) sync();
  }, 30000);
}
sync();
document.addEventListener(
  "error",
  (e) => {
    const img = e.target;
    if (img.matches?.("img.product-photo")) {
      img.classList.remove("product-photo");
      img.src = img.dataset.alt;
    }
  },
  true,
);
