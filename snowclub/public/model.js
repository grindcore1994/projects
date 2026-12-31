export function update(db, me, { action, id, item }) {
  let g = db.gifts.find((g) => g.id === id);
  function check(valid, msg = "Список изменился. Обнови страницу.") {
    if (!valid) throw Error(msg);
  }
  const self = db.users.find((u) => u.id === me);
  const count = () => db.gifts.filter((g) => g.owner === me).length;
  if (action === "add" || action === "remove")
    self.peak = Math.max(self.peak || 0, count());
  if (action === "portrait") {
    check(
      Number.isInteger(item?.face) && item.face >= 0 && item.face < 8,
      "Выбери один из восьми портретов",
    );
    self.face = item.face;
    return;
  }
  if (action === "add") {
    let { name, url, price, note } = item;
    check(
      typeof name === "string" &&
        name.trim() &&
        name.length <= 90 &&
        typeof note === "string" &&
        note.length <= 200 &&
        Number.isInteger(price) &&
        price > 0 &&
        price <= 1e8,
      "Проверь название и цену",
    );
    check(
      typeof url === "string" &&
        url.length <= 1500 &&
        (!url || (/^https?:\/\//i.test(url) && new URL(url).hostname)),
      "Проверь ссылку",
    );
    db.gifts.unshift({
      photo: productPhoto(item.photo),
      name,
      url,
      price,
      note,
      id: crypto.randomUUID(),
      owner: me,
    });
    self.peak = Math.max(self.peak, count());
  } else if (action === "remove") {
    check(g?.owner === me && !g.by);
    db.gifts = db.gifts.filter((x) => x !== g);
  } else if (action === "take") {
    check(g && !g.by && g.owner !== me, "Этот подарок уже занят");
    g.by = me;
  } else if (action === "release") {
    check(g?.by === me && !g.bought);
    delete g.by;
  } else if (action === "buy") {
    check(g?.by === me && !g.bought);
    g.bought = true;
  } else check(action === "read");
}
export function view(db, me) {
  return {
    me,
    users: db.users.map((u) => {
      const wishes = db.gifts.filter((g) => g.owner === u.id).length;
      const purchases = db.gifts.filter((g) => g.by === u.id && g.bought);
      const spend = purchases.reduce(
        (sum, g) => sum + Math.ceil(g.price / 100),
        0,
      );
      return {
        ...u,
        wishes,
        peak: Math.max(u.peak || 0, wishes),
        bought: purchases.length,
        friends: new Set(purchases.map((g) => g.owner)).size,
        spend,
        points: spend + wishes * 5,
      };
    }),
    gifts: db.gifts.map(({ by, bought, ...g }) => ({
      ...g,
      taken: !!by,
      mine: by === me,
      bought: by === me && bought,
    })),
  };
}
export function productPhoto(raw) {
  if (typeof raw !== "string" || raw.length > 1800) return;
  try {
    const u = new URL(raw);
    if (
      u.protocol === "https:" &&
      !u.username &&
      !u.password &&
      !u.port &&
      /(^|\.)(avatars\.mds\.yandex\.net|avatars\.mds\.yandex\.ru|avatars\.yandex\.net|img\.avito\.st|img\.avito\.ru|ozone\.ru|ozon\.ru|wbbasket\.ru|wbcontent\.net|wildberries\.ru|wb\.ru|wbstatic\.net)$/.test(
        u.hostname,
      )
    )
      return u.href;
  } catch {}
}
