/*
    DARKREC - EMOJIRATOR v1.4
    Генератор Telegram emoji-паков для Adobe After Effects
    Стиль: darkrec.io (тёмный, белый логотип, акцент #FE3E41)

    УСТАНОВКА:
      Скопировать DARKREC_Emojirator.jsx и DARKREC_logo.png в
      /Applications/Adobe After Effects <версия>/Scripts/ScriptUI Panels/
    ОТКРЫТЬ: Window > DARKREC_Emojirator.jsx

    Telegram custom emoji: 100x100 px, WEBM/VP9 с альфой, до 3 сек, до 64 КБ.
    Превью рендерится самим After Effects (saveFrameToPng) — что видишь, то и получишь.
*/

(function (thisObj) {

    // ---------------------------------------------------------------- helpers

    function hx(h) {
        h = ("" + h).replace("#", "");
        return [
            parseInt(h.substring(0, 2), 16) / 255,
            parseInt(h.substring(2, 4), 16) / 255,
            parseInt(h.substring(4, 6), 16) / 255
        ];
    }

    function clamp(v, a, b) { return Math.max(a, Math.min(b, v)); }
    function pad2(n) { return (n < 10 ? "0" : "") + n; }

    var BRAND = hx("#FE3E41");   // акцент darkrec.io
    var INK   = hx("#111115");   // фон шапки

    // ---------------------------------------------------------------- data

    var PALETTES = [
        { name: "ACID",       bg1: "#131313", bg2: "#1F1F1F", fg: "#C6FF00", st: "#000000" },
        { name: "КОБАЛЬТ",    bg1: "#2A4BFF", bg2: "#0A1C86", fg: "#FFFFFF", st: "#051043" },
        { name: "ПЕРСИК",     bg1: "#FFC29E", bg2: "#FF8E6E", fg: "#4A1A08", st: "#FFFFFF" },
        { name: "ЛАВАНДА",    bg1: "#CBB7FA", bg2: "#9B7BF0", fg: "#2A1650", st: "#FFFFFF" },
        { name: "МЯТА",       bg1: "#A6F0CF", bg2: "#5FD9A9", fg: "#073B2A", st: "#FFFFFF" },
        { name: "МОККО",      bg1: "#A47864", bg2: "#6E4B3A", fg: "#F7EFE7", st: "#3E2A20" },
        { name: "АЛЫЙ",       bg1: "#FF3B30", bg2: "#B30E0E", fg: "#FFF4E6", st: "#6E0505" },
        { name: "НЕОН-РОЗА",  bg1: "#FF3E8E", bg2: "#C4126B", fg: "#FFE6F2", st: "#5C0A33" },
        { name: "ГРАФИТ",     bg1: "#2C2C30", bg2: "#141416", fg: "#EDEDED", st: "#000000" },
        { name: "КРЕМ",       bg1: "#F7F2E8", bg2: "#EADFCB", fg: "#191919", st: "#C8B896" },
        { name: "ГРЕЙП",      bg1: "#8A2BFF", bg2: "#3C0D96", fg: "#EFE3FF", st: "#24065C" },
        { name: "СОЛНЦЕ",     bg1: "#FFD60A", bg2: "#FF9F0A", fg: "#1A1200", st: "#FFFFFF" },
        { name: "ОКЕАН",      bg1: "#00C6FF", bg2: "#0072FF", fg: "#FFFFFF", st: "#003B66" },
        { name: "ЛАЙМ-АКВА",  bg1: "#A8FF78", bg2: "#78FFD6", fg: "#063825", st: "#FFFFFF" },
        { name: "ЗАКАТ",      bg1: "#FF512F", bg2: "#F09819", fg: "#FFF7E8", st: "#7A1E00" },
        { name: "ФЛАМИНГО",   bg1: "#FFC3A0", bg2: "#FFAFBD", fg: "#6E1B3C", st: "#FFFFFF" },
        { name: "ИЗУМРУД",    bg1: "#11998E", bg2: "#38EF7D", fg: "#EFFFF6", st: "#054C38" },
        { name: "ПУРПУР",     bg1: "#41295A", bg2: "#2F0743", fg: "#E7C9FF", st: "#14001F" },
        { name: "РОЗ-ЗОЛОТО", bg1: "#B76E79", bg2: "#EACDA3", fg: "#4A1E24", st: "#FFF4E6" },
        { name: "СТАЛЬ",      bg1: "#BDC3C7", bg2: "#2C3E50", fg: "#FFFFFF", st: "#10181F" },
        { name: "ВИШНЯ",      bg1: "#EB3349", bg2: "#F45C43", fg: "#FFE9E4", st: "#70000E" },
        { name: "ЛЁД",        bg1: "#E0EAFC", bg2: "#CFDEF3", fg: "#1B3A5C", st: "#FFFFFF" },
        { name: "ХАКИ",       bg1: "#3CA55C", bg2: "#B5AC49", fg: "#F4FFE0", st: "#274A22" },
        { name: "СИРЕНЬ-МЁД", bg1: "#C471F5", bg2: "#FA71CD", fg: "#FFFFFF", st: "#6A0D63" },
        { name: "ГЛУБИНА",    bg1: "#000428", bg2: "#004E92", fg: "#CFE9FF", st: "#00101F" },
        { name: "МАНГО",      bg1: "#FFE259", bg2: "#FFA751", fg: "#4A2A00", st: "#FFFFFF" },
        { name: "АМЕТИСТ",    bg1: "#9D50BB", bg2: "#6E48AA", fg: "#F3E8FF", st: "#2C0F45" },
        { name: "КОРАЛЛ",     bg1: "#FF7E5F", bg2: "#FEB47B", fg: "#5C1A00", st: "#FFF3EA" },
        { name: "БИРЮЗА",     bg1: "#136A8A", bg2: "#267871", fg: "#DFFCF7", st: "#032E33" },
        { name: "СМОЛА",      bg1: "#232526", bg2: "#414345", fg: "#FF6B35", st: "#000000" },
        { name: "БАБЛГАМ",    bg1: "#FC5C7D", bg2: "#6A82FB", fg: "#FFFFFF", st: "#3A1140" },
        { name: "ЛИМОНАД",    bg1: "#F8FFAE", bg2: "#43C6AC", fg: "#0E4D43", st: "#FFFFFF" },
        { name: "МАРС",       bg1: "#C31432", bg2: "#240B36", fg: "#FFD9DE", st: "#12000E" },
        { name: "ЗОЛОТО",     bg1: "#F7D060", bg2: "#B8860B", fg: "#241800", st: "#FFF2C6" },
        { name: "СНЕГ",       bg1: "#FCFCFC", bg2: "#E9E9E9", fg: "#111111", st: "#C9C9C9" },
        { name: "ВУЛКАН",     bg1: "#F83600", bg2: "#F9D423", fg: "#3A0A00", st: "#FFF7DE" }
    ];

    var RU_CHARS  = "АБВГДЕЁЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ";
    var EN_CHARS  = "ABCDEFGHIJKLMNOPQRSTUVWXYZ";
    var NUM_CHARS = "0123456789";
    var SYM_DEFAULT = "!?.,:;@#%&*+-=()$€₽♥";

    var SYMNAMES = {
        "!": "vosklic", "?": "vopros", ".": "tochka", ",": "zapyataya",
        ":": "dvoetochie", ";": "tochka-zpt", "@": "sobaka", "#": "resh",
        "%": "procent", "&": "amper", "*": "zvezda", "+": "plus",
        "-": "minus", "=": "ravno", "(": "skobka-lev", ")": "skobka-prav",
        "$": "dollar", "€": "evro", "₽": "rubl", "♥": "serdce",
        "/": "slash", "\\": "backslash", "<": "menshe", ">": "bolshe"
    };

    function collectFonts() {
        var list = [];
        try {
            if (app.fonts && app.fonts.allFonts) {
                var groups = app.fonts.allFonts;
                for (var i = 0; i < groups.length; i++) {
                    var fam = groups[i];
                    for (var j = 0; j < fam.length; j++) {
                        var f = fam[j];
                        list.push({
                            label: f.familyName + "  /  " + f.styleName,
                            ps: f.postScriptName,
                            family: f.familyName,
                            style: f.styleName
                        });
                    }
                }
            }
        } catch (e) {}
        if (list.length === 0) {
            var FB = [
                ["Arial Bold", "Arial-BoldMT", "Arial", "Bold"],
                ["Arial Black", "Arial-Black", "Arial Black", "Regular"],
                ["Helvetica Bold", "Helvetica-Bold", "Helvetica", "Bold"],
                ["Impact", "Impact", "Impact", "Regular"],
                ["Futura Bold", "Futura-Bold", "Futura", "Bold"],
                ["Georgia Bold", "Georgia-Bold", "Georgia", "Bold"],
                ["Verdana Bold", "Verdana-Bold", "Verdana", "Bold"],
                ["Courier New Bold", "CourierNewPS-BoldMT", "Courier New", "Bold"],
                ["Times Bold", "TimesNewRomanPS-BoldMT", "Times New Roman", "Bold"]
            ];
            for (var k = 0; k < FB.length; k++) {
                list.push({ label: FB[k][0], ps: FB[k][1], family: FB[k][2], style: FB[k][3] });
            }
        }
        return list;
    }

    var FONTS = collectFonts();

    function defaultFontIndex() {
        var wantPS = ["Arial-BoldMT", "Helvetica-Bold", "HelveticaNeue-Bold", "Impact"];
        var i, w;
        for (w = 0; w < wantPS.length; w++) {
            for (i = 0; i < FONTS.length; i++) {
                if (FONTS[i].ps === wantPS[w]) return i;
            }
        }
        for (i = 0; i < FONTS.length; i++) {
            if (FONTS[i].style && FONTS[i].style.toLowerCase() === "bold") return i;
        }
        return 0;
    }

    // ---------------------------------------------------------------- state

    var state = {
        palLabel: PALETTES[0].name,
        colors: {
            bg1: hx(PALETTES[0].bg1),
            bg2: hx(PALETTES[0].bg2),
            fg:  hx(PALETTES[0].fg),
            st:  hx(PALETTES[0].st)
        },
        grad: 1,       // 0 сплошной, 1 вниз, 2 вправо, 3 диагональ, 4 радиальный
        plate: 2,      // 0 нет, 1 квадрат, 2 скруглённый, 3 круг/капсула
        radius: 40,
        sizePct: 62,
        strokeOn: false,
        strokeW: 3,
        plateStrokeOn: false
    };

    var lastMade = [];
    var pvCounter = 0;

    // ---------------------------------------------------------------- AE build

    function roundRectShape(w, h, r) {
        r = clamp(r, 0, Math.min(w, h) / 2);
        var k = r * 0.55228475;
        var s = new Shape();
        s.vertices    = [[r, 0], [w - r, 0], [w, r], [w, h - r], [w - r, h], [r, h], [0, h - r], [0, r]];
        s.outTangents = [[0, 0], [k, 0], [0, 0], [0, k], [0, 0], [-k, 0], [0, 0], [0, -k]];
        s.inTangents  = [[-k, 0], [0, 0], [0, -k], [0, 0], [k, 0], [0, 0], [0, k], [0, 0]];
        s.closed = true;
        return s;
    }

    function ellipseShapeAE(w, h) {
        var kx = (w / 2) * 0.55228475;
        var ky = (h / 2) * 0.55228475;
        var s = new Shape();
        s.vertices    = [[w / 2, 0], [w, h / 2], [w / 2, h], [0, h / 2]];
        s.outTangents = [[kx, 0], [0, ky], [-kx, 0], [0, -ky]];
        s.inTangents  = [[-kx, 0], [0, -ky], [kx, 0], [0, ky]];
        s.closed = true;
        return s;
    }

    function plateRadiusPx(cfg, w, h) {
        if (cfg.plate === 1) return 4;
        if (cfg.plate === 2) return Math.min(w, h) / 2 * (cfg.radius / 100);
        if (cfg.plate === 3) return Math.min(w, h) / 2;
        return 0;
    }

    function addPlate(comp, w, h, cfg) {
        var solid = comp.layers.addSolid([1, 1, 1], "plate", w, h, 1, comp.duration);
        var r = plateRadiusPx(cfg, w, h);
        var mask = solid.property("ADBE Mask Parade").addProperty("ADBE Mask Atom");
        var shape = (cfg.plate === 3 && w === h) ? ellipseShapeAE(w, h) : roundRectShape(w, h, r);
        mask.property("ADBE Mask Shape").setValue(shape);

        var c1 = cfg.colors.bg1;
        var c2 = (cfg.grad === 0) ? cfg.colors.bg1 : cfg.colors.bg2;
        var p0 = [w / 2, 0], p1 = [w / 2, h];
        if (cfg.grad === 2) { p0 = [0, h / 2]; p1 = [w, h / 2]; }
        else if (cfg.grad === 3) { p0 = [0, 0]; p1 = [w, h]; }
        else if (cfg.grad === 4) { p0 = [w / 2, h / 2]; p1 = [w, h]; }

        var fx = solid.property("ADBE Effect Parade").addProperty("ADBE Ramp");
        fx.property("ADBE Ramp-0001").setValue(p0);
        fx.property("ADBE Ramp-0002").setValue(c1);
        fx.property("ADBE Ramp-0003").setValue(p1);
        fx.property("ADBE Ramp-0004").setValue(c2);
        try { fx.property("ADBE Ramp-0005").setValue(cfg.grad === 4 ? 2 : 1); } catch (eShape) {}

        if (cfg.plateStroke) {
            try {
                var se = solid.property("ADBE Effect Parade").addProperty("ADBE Stroke");
                try { se.property("Color").setValue(cfg.colors.st); } catch (a) {}
                try { se.property("Brush Size").setValue(cfg.strokeW * 2); } catch (b) {}
                try { se.property("All Masks").setValue(true); } catch (c) {}
            } catch (eStroke) {}
        }
        return solid;
    }

    function addTextRaw(comp, str, cfg) {
        var tl = comp.layers.addText(str);
        var d = tl.property("Source Text").value;
        d.resetCharStyle();
        try { d.font = cfg.font.ps; } catch (e) {}
        d.fontSize = 72;
        d.applyFill = true;
        d.fillColor = cfg.colors.fg;
        if (cfg.stroke) {
            d.applyStroke = true;
            d.strokeColor = cfg.colors.st;
            d.strokeWidth = cfg.strokeW;
            d.strokeOverFill = false;
        } else {
            d.applyStroke = false;
        }
        tl.property("Source Text").setValue(d);
        return tl;
    }

    function fitToBox(tl, boxW, boxH) {
        for (var pass = 0; pass < 2; pass++) {
            var r = tl.sourceRectAtTime(0, false);
            if (r.width <= 0 || r.height <= 0) return;
            var d = tl.property("Source Text").value;
            var s = Math.min(boxW / r.width, boxH / r.height);
            d.fontSize = clamp(d.fontSize * s, 4, 500);
            tl.property("Source Text").setValue(d);
        }
    }

    function fitToHeight(tl, boxH) {
        for (var pass = 0; pass < 2; pass++) {
            var r = tl.sourceRectAtTime(0, false);
            if (r.height <= 0) return;
            var d = tl.property("Source Text").value;
            d.fontSize = clamp(d.fontSize * (boxH / r.height), 4, 500);
            tl.property("Source Text").setValue(d);
        }
    }

    function centerLayer(tl, x, y) {
        var r = tl.sourceRectAtTime(0, false);
        tl.anchorPoint.setValue([r.left + r.width / 2, r.top + r.height / 2]);
        tl.position.setValue([x, y]);
    }

    // единый кегль на весь набор: меряет все знаки, возвращает общий размер
    // и общую вертикаль (якорь относительно базовой линии)
    function computeUniform(proj, cfg, chars) {
        if (!chars || !chars.length) return null;
        var tmp = proj.items.addComp("_tmp_uniform", 100, 100, 1, 1, cfg.fps);
        var tl = addTextRaw(tmp, "Ш", cfg);
        var maxW = 0, minTop = 1e9, maxBot = -1e9;
        for (var i = 0; i < chars.length; i++) {
            var d = tl.property("Source Text").value;
            d.text = chars[i];
            d.fontSize = 72;
            tl.property("Source Text").setValue(d);
            var r = tl.sourceRectAtTime(0, false);
            if (r.width <= 0 || r.height <= 0) continue;
            if (r.width > maxW) maxW = r.width;
            if (r.top < minTop) minTop = r.top;
            if (r.top + r.height > maxBot) maxBot = r.top + r.height;
        }
        tmp.remove();
        if (maxW <= 0 || maxBot <= minTop) return null;
        var box = 100 * cfg.sizePct / 100;
        var s = Math.min(box / maxW, box / (maxBot - minTop));
        return { size: clamp(72 * s, 4, 500), anchorY: (minTop + maxBot) / 2 * s };
    }

    // ставит глиф общим кеглем на общую базовую линию, центр по горизонтали свой
    function placeGlyphUniform(tl, uni) {
        var d = tl.property("Source Text").value;
        d.fontSize = uni.size;
        tl.property("Source Text").setValue(d);
        var r = tl.sourceRectAtTime(0, false);
        tl.anchorPoint.setValue([r.left + r.width / 2, uni.anchorY]);
        tl.position.setValue([50, 50]);
    }

    // буквы и цифры включённых наборов — эталон для единого кегля
    function uniCharsFromCfg(cfg) {
        var chars = [];
        if (cfg.useRU) chars = chars.concat(RU_CHARS.split(""));
        if (cfg.useEN) chars = chars.concat(EN_CHARS.split(""));
        if (cfg.useNum) chars = chars.concat(NUM_CHARS.split(""));
        if (chars.length === 0 && cfg.useSym) {
            for (var i = 0; i < cfg.symbols.length; i++) {
                var c = cfg.symbols.charAt(i);
                if (c !== " ") chars.push(c);
            }
        }
        return chars;
    }

    function compSafeName(ch, prefix) {
        if (prefix === "SYM") {
            var n = SYMNAMES[ch];
            return "SYM_" + (n ? n : ("u" + ch.charCodeAt(0)));
        }
        return prefix + "_" + ch;
    }

    function bannerSafeName(phrase) {
        var s = phrase.toUpperCase().replace(/[\\\/:*?"<>|]/g, "").replace(/\s+/g, "-");
        if (s.length > 24) s = s.substring(0, 24);
        return "BNR_" + s;
    }

    // анимации баннеров: без изменения размеров, бесшовный цикл
    function applyBannerFx(comp, plateLayer, textLayer, cfg, W) {
        if (cfg.fxFloat && textLayer) {
            try {
                textLayer.position.expression =
                    "[value[0], value[1]+2.5*Math.sin(time*4*Math.PI/thisComp.duration)]";
            } catch (e1) {}
        }
        if (cfg.fxSway && textLayer) {
            try {
                textLayer.rotation.expression =
                    "1.2*Math.sin(time*4*Math.PI/thisComp.duration)";
            } catch (e2) {}
        }
        if (cfg.fxSweep) {
            var adj = null;
            try {
                adj = comp.layers.addSolid([1, 1, 1], "fx_sweep", W, 100, 1, comp.duration);
                adj.adjustmentLayer = true;
                var sw = adj.property("ADBE Effect Parade").addProperty("CC Light Sweep");
                try { sw.property("Width").setValue(45); } catch (a) {}
                try { sw.property("Sweep Intensity").setValue(22); } catch (b) {}
                try { sw.property("Direction").setValue(30); } catch (c) {}
                try { sw.property("Edge Intensity").setValue(35); } catch (d) {}
                sw.property("Center").expression =
                    "p=thisComp.duration; d=Math.min(1.4,p*0.5); ph=Math.min(1,(time%p)/d);" +
                    "[linear(ph,0,1,-width*0.2,width*1.2), height/2]";
            } catch (e3) {
                try { if (adj) adj.remove(); } catch (e4) {}
            }
        }
    }

    // мастер-композиция баннера (общая для пака и превью)
    function buildBannerMaster(proj, phrase, cfg, parentFolder) {
        var sideMargin = (cfg.plate === 3) ? 50 : 24;
        var box = 100 * cfg.sizePct / 100;

        var tmp = proj.items.addComp("_tmp_measure", 100, 100, 1, 1, cfg.fps);
        var mt = addTextRaw(tmp, phrase, cfg);
        fitToHeight(mt, box);
        var mr = mt.sourceRectAtTime(0, false);
        var W = Math.ceil((mr.width + sideMargin * 2) / 100) * 100;
        W = clamp(W, 100, 1600);
        tmp.remove();

        var master = proj.items.addComp(bannerSafeName(phrase), W, 100, 1, cfg.dur, cfg.fps);
        if (parentFolder) master.parentFolder = parentFolder;
        master.bgColor = [0.08, 0.08, 0.08];
        var plateL = null;
        if (cfg.plate > 0) plateL = addPlate(master, W, 100, cfg);
        var bt = addTextRaw(master, phrase, cfg);
        fitToHeight(bt, box);
        var br = bt.sourceRectAtTime(0, false);
        if (br.width > W - sideMargin * 2) fitToBox(bt, W - sideMargin * 2, box);
        centerLayer(bt, W / 2, 50);
        applyBannerFx(master, plateL, bt, cfg, W);
        return { comp: master, W: W };
    }

    function buildPack(cfg, onProgress) {
        var proj = app.project;
        var root = proj.items.addFolder("DARKREC PACK · " + cfg.palLabel);
        var made = [];
        var glyphComps = [];

        var sets = [];
        if (cfg.useRU)  sets.push({ folder: "01 RU А-Я",   chars: RU_CHARS.split(""),  prefix: "RU" });
        if (cfg.useEN)  sets.push({ folder: "02 EN A-Z",   chars: EN_CHARS.split(""),  prefix: "EN" });
        if (cfg.useNum) sets.push({ folder: "03 Цифры",    chars: NUM_CHARS.split(""), prefix: "NUM" });
        if (cfg.useSym) {
            var symChars = [];
            for (var sc = 0; sc < cfg.symbols.length; sc++) {
                var c = cfg.symbols.charAt(sc);
                if (c !== " ") symChars.push(c);
            }
            if (symChars.length) sets.push({ folder: "04 Символы", chars: symChars, prefix: "SYM" });
        }

        var phrases = [];
        for (var b = 0; b < cfg.banners.length; b++) {
            var ph = cfg.banners[b].replace(/^\s+|\s+$/g, "");
            if (ph.length) phrases.push(ph);
        }

        var total = phrases.length;
        for (var t = 0; t < sets.length; t++) total += sets[t].chars.length;
        var done = 0;
        var box = 100 * cfg.sizePct / 100;

        var uni = null;
        if (cfg.uniform) uni = computeUniform(proj, cfg, uniCharsFromCfg(cfg));

        for (var si = 0; si < sets.length; si++) {
            var set = sets[si];
            var folder = proj.items.addFolder(set.folder);
            folder.parentFolder = root;
            for (var ci = 0; ci < set.chars.length; ci++) {
                var ch = set.chars[ci];
                var comp = proj.items.addComp(compSafeName(ch, set.prefix), 100, 100, 1, cfg.dur, cfg.fps);
                comp.parentFolder = folder;
                comp.bgColor = [0.08, 0.08, 0.08];
                if (cfg.plate > 0) addPlate(comp, 100, 100, cfg);
                var tl = addTextRaw(comp, ch, cfg);
                var placed = false;
                if (uni) {
                    placeGlyphUniform(tl, uni);
                    var gr = tl.sourceRectAtTime(0, false);
                    // символ шире/выше квадрата при общем кегле — ужимаем только его
                    if (gr.width <= box + 0.5 && gr.height <= box + 0.5) placed = true;
                }
                if (!placed) {
                    fitToBox(tl, box, box);
                    centerLayer(tl, 50, 50);
                }
                made.push(comp);
                glyphComps.push(comp);
                done++;
                onProgress(done, total);
            }
        }

        if (phrases.length) {
            var bf = proj.items.addFolder("05 Баннеры");
            bf.parentFolder = root;
            for (var pi = 0; pi < phrases.length; pi++) {
                var bm = buildBannerMaster(proj, phrases[pi], cfg, bf);
                made.push(bm.comp);
                var N = bm.W / 100;
                for (var ti = 0; ti < N; ti++) {
                    var tile = proj.items.addComp(bm.comp.name + "_" + pad2(ti + 1), 100, 100, 1, cfg.dur, cfg.fps);
                    tile.parentFolder = bf;
                    tile.bgColor = [0.08, 0.08, 0.08];
                    var L = tile.layers.add(bm.comp);
                    L.position.setValue([bm.W / 2 - ti * 100, 50]);
                    made.push(tile);
                }
                done++;
                onProgress(done, total);
            }
        }

        if (cfg.grid && glyphComps.length) {
            var cols = 10;
            var rows = Math.ceil(glyphComps.length / cols);
            var grid = proj.items.addComp("ПРЕВЬЮ СЕТКА", cols * 100, rows * 100, 1, cfg.dur, cfg.fps);
            grid.parentFolder = root;
            grid.bgColor = [0.08, 0.08, 0.08];
            for (var g = 0; g < glyphComps.length; g++) {
                var gl = grid.layers.add(glyphComps[g]);
                gl.position.setValue([(g % cols) * 100 + 50, Math.floor(g / cols) * 100 + 50]);
            }
            made.push(grid);
        }

        return made;
    }

    // ---------------------------------------------------------------- UI

    var win = (thisObj instanceof Panel)
        ? thisObj
        : new Window("palette", "DARKREC - EMOJIRATOR", undefined, { resizeable: true });

    win.orientation = "column";
    win.alignChildren = ["fill", "top"];
    win.spacing = 7;
    win.margins = 12;

    function fillRect(g, x, y, w, h, c, a) {
        g.newPath();
        g.rectPath(x, y, w, h);
        g.fillPath(g.newBrush(g.BrushType.SOLID_COLOR, [c[0], c[1], c[2], a === undefined ? 1 : a]));
    }

    function repaint(ctrl) {
        try { ctrl.notify("onDraw"); } catch (e) {}
    }

    // --- hero-шапка в стиле darkrec.io
    var logoImg = null;
    try {
        var lf = new File(new File($.fileName).parent.fsName + "/DARKREC_logo.png");
        if (lf.exists) logoImg = ScriptUI.newImage(lf.fsName);
    } catch (eLogo) {}

    var hero = win.add("iconbutton", undefined, undefined, { style: "toolbutton" });
    hero.preferredSize = [300, 48];
    hero.alignment = ["fill", "top"];
    hero.onDraw = function () {
        var g = this.graphics;
        var w = this.size[0], h = this.size[1];
        fillRect(g, 0, 0, w, h, INK);
        var x = 12;
        if (logoImg) {
            try {
                g.drawImage(logoImg, x, (h - 2 - 30) / 2, 28, 30);
                x += 40;
            } catch (eD) {}
        }
        try {
            var f1 = ScriptUI.newFont(g.font.name, "BOLD", 16);
            var d1 = g.measureString("DARKREC", f1);
            var w1 = d1.width !== undefined ? d1.width : d1[0];
            var hh1 = d1.height !== undefined ? d1.height : d1[1];
            var ty = (h - 2 - hh1) / 2;
            g.drawString("DARKREC", g.newPen(g.PenType.SOLID_COLOR, [1, 1, 1, 1], 1), x, ty, f1);
            g.drawString("EMOJIRATOR", g.newPen(g.PenType.SOLID_COLOR, [0.55, 0.55, 0.58, 1], 1), x + w1 + 8, ty, f1);
        } catch (eS) {}
        fillRect(g, 0, h - 2, w, 2, BRAND);
    };

    // --- две колонки
    var main = win.add("group");
    main.orientation = "row";
    main.alignChildren = ["fill", "top"];
    main.spacing = 10;

    var colL = main.add("group");
    colL.orientation = "column";
    colL.alignChildren = ["fill", "top"];
    colL.spacing = 7;

    var colR = main.add("group");
    colR.orientation = "column";
    colR.alignChildren = ["fill", "top"];
    colR.spacing = 7;

    // ================= ЛЕВАЯ КОЛОНКА =================

    var palPanel = colL.add("panel", undefined, "ПАЛИТРА");
    palPanel.orientation = "column";
    palPanel.alignChildren = ["left", "top"];
    palPanel.margins = 9;
    palPanel.spacing = 4;

    var swatches = [];
    var palName = null;

    function addSwatchRow(from, to) {
        var row = palPanel.add("group");
        row.orientation = "row";
        row.spacing = 3;
        for (var i = from; i < to && i < PALETTES.length; i++) {
            var sw = row.add("iconbutton", undefined, undefined, { style: "toolbutton" });
            sw.preferredSize = [21, 21];
            sw.idx = i;
            sw.helpTip = PALETTES[i].name;
            sw.onDraw = function () {
                var g = this.graphics;
                var p = PALETTES[this.idx];
                var w = this.size[0], h = this.size[1];
                fillRect(g, 0, 0, w, h / 2, hx(p.bg1));
                fillRect(g, 0, h / 2, w, h / 2, hx(p.bg2));
                fillRect(g, w / 2 - 5, h / 2 - 1.5, 10, 3, hx(p.fg));
                if (state.palLabel === p.name) {
                    try {
                        var pen = g.newPen(g.PenType.SOLID_COLOR, [1, 1, 1, 1], 2);
                        g.newPath();
                        g.rectPath(1, 1, w - 2, h - 2);
                        g.strokePath(pen);
                    } catch (e) {}
                }
            };
            sw.onClick = function () {
                var p = PALETTES[this.idx];
                state.palLabel = p.name;
                state.colors = { bg1: hx(p.bg1), bg2: hx(p.bg2), fg: hx(p.fg), st: hx(p.st) };
                palName.text = p.name;
                for (var s = 0; s < swatches.length; s++) repaint(swatches[s]);
                for (var wI = 0; wI < wells.length; wI++) repaint(wells[wI]);
                markStale();
            };
            swatches.push(sw);
        }
    }
    addSwatchRow(0, 9);
    addSwatchRow(9, 18);
    addSwatchRow(18, 27);
    addSwatchRow(27, 36);
    palName = palPanel.add("statictext", undefined, PALETTES[0].name);
    palName.preferredSize = [150, 15];

    // --- свои цвета и фон
    var colorPanel = colL.add("panel", undefined, "ЦВЕТА И ФОН");
    colorPanel.orientation = "column";
    colorPanel.alignChildren = ["left", "top"];
    colorPanel.margins = 9;
    colorPanel.spacing = 5;

    var wells = [];
    var wellRow = colorPanel.add("group");
    wellRow.orientation = "row";
    wellRow.spacing = 8;

    function addWell(key, label) {
        var grp = wellRow.add("group");
        grp.orientation = "column";
        grp.alignChildren = ["center", "top"];
        grp.spacing = 2;
        var wl = grp.add("iconbutton", undefined, undefined, { style: "toolbutton" });
        wl.preferredSize = [24, 24];
        wl.key = key;
        wl.helpTip = label + " — клик: выбрать цвет";
        wl.onDraw = function () {
            var g = this.graphics;
            var c = state.colors[this.key];
            var w = this.size[0], h = this.size[1];
            fillRect(g, 0, 0, w, h, c);
            try {
                var pen = g.newPen(g.PenType.SOLID_COLOR, [0.4, 0.4, 0.4, 1], 1);
                g.newPath();
                g.rectPath(0.5, 0.5, w - 1, h - 1);
                g.strokePath(pen);
            } catch (e) {}
        };
        wl.onClick = function () {
            var cur = state.colors[this.key];
            var hexNum = (Math.round(cur[0] * 255) << 16) | (Math.round(cur[1] * 255) << 8) | Math.round(cur[2] * 255);
            var res = -1;
            try { res = $.colorPicker(hexNum); } catch (e) {}
            if (res !== -1) {
                state.colors[this.key] = [((res >> 16) & 255) / 255, ((res >> 8) & 255) / 255, (res & 255) / 255];
                state.palLabel = "СВОЯ СХЕМА";
                palName.text = "СВОЯ СХЕМА";
                for (var s = 0; s < swatches.length; s++) repaint(swatches[s]);
                repaint(this);
                markStale();
            }
        };
        var t = grp.add("statictext", undefined, label);
        t.graphics.font = ScriptUI.newFont(t.graphics.font.name, "REGULAR", 9);
        wells.push(wl);
    }
    addWell("bg1", "Фон 1");
    addWell("bg2", "Фон 2");
    addWell("fg", "Знак");
    addWell("st", "Обводка");

    var gradDD = colorPanel.add("dropdownlist", undefined,
        ["Сплошной цвет", "Градиент вниз", "Градиент вправо", "Градиент по диагонали", "Радиальный"]);
    gradDD.selection = state.grad;
    gradDD.preferredSize = [200, 22];
    gradDD.onChange = function () {
        state.grad = this.selection.index;
        markStale();
    };

    // --- шрифт и знак
    var fontPanel = colL.add("panel", undefined, "ШРИФТ И ЗНАК");
    fontPanel.orientation = "column";
    fontPanel.alignChildren = ["fill", "top"];
    fontPanel.margins = 9;
    fontPanel.spacing = 5;

    var fontFilter = fontPanel.add("edittext", undefined, "");
    fontFilter.helpTip = "Фильтр по имени шрифта. Enter для применения.";

    var fontDD = fontPanel.add("dropdownlist", undefined, []);
    fontDD.preferredSize = [200, 22];
    var fontIdxMap = [];

    function rebuildFontDD(selectPS) {
        var q = fontFilter.text.toLowerCase();
        fontDD.removeAll();
        fontIdxMap = [];
        for (var i = 0; i < FONTS.length; i++) {
            if (!q || FONTS[i].label.toLowerCase().indexOf(q) >= 0) {
                fontDD.add("item", FONTS[i].label);
                fontIdxMap.push(i);
            }
        }
        if (fontIdxMap.length === 0) {
            fontDD.add("item", "— ничего не найдено —");
            fontIdxMap.push(defaultFontIndex());
        }
        var sel = 0;
        if (selectPS) {
            for (var s = 0; s < fontIdxMap.length; s++) {
                if (FONTS[fontIdxMap[s]].ps === selectPS) { sel = s; break; }
            }
        }
        fontDD.selection = sel;
    }

    function currentFont() {
        var i = fontDD.selection ? fontDD.selection.index : 0;
        return FONTS[fontIdxMap[i] !== undefined ? fontIdxMap[i] : 0];
    }

    var cyrWarn = fontPanel.add("statictext", undefined, "");
    cyrWarn.preferredSize = [200, 14];
    try {
        cyrWarn.graphics.foregroundColor = cyrWarn.graphics.newPen(
            cyrWarn.graphics.PenType.SOLID_COLOR, [BRAND[0], BRAND[1], BRAND[2], 1], 1);
    } catch (eCW) {}

    function checkCyrillic() {
        var res = null;
        var fnt = currentFont();
        try {
            if (fnt && app.fonts && app.fonts.getFontsByPostScriptName) {
                var arr = app.fonts.getFontsByPostScriptName(fnt.ps);
                var fo = (arr && arr.length) ? arr[0] : null;
                if (fo && fo.hasGlyphsFor) res = fo.hasGlyphsFor("АБЯЁжя");
            }
        } catch (e) {}
        cyrWarn.text = (res === false) ? "! Шрифт без кириллицы" : "";
    }

    rebuildFontDD(FONTS[defaultFontIndex()].ps);
    checkCyrillic();
    fontFilter.onChange = function () { rebuildFontDD(null); checkCyrillic(); markStale(); };
    fontDD.onChange = function () { checkCyrillic(); markStale(); };

    var sizeGrp = fontPanel.add("group");
    sizeGrp.orientation = "row";
    sizeGrp.add("statictext", undefined, "Размер");
    var sizeSl = sizeGrp.add("slider", undefined, state.sizePct, 40, 92);
    sizeSl.preferredSize = [105, 20];
    var sizeVal = sizeGrp.add("statictext", undefined, state.sizePct + "%");
    sizeVal.preferredSize = [38, 15];
    sizeSl.onChanging = function () {
        state.sizePct = Math.round(this.value);
        sizeVal.text = state.sizePct + "%";
        markStale();
    };

    var uniformCb = fontPanel.add("checkbox", undefined, "Единый размер набора");
    uniformCb.value = true;
    uniformCb.helpTip = "Один кегль и общая базовая линия для всех букв и цифр — знаки не пляшут по размеру. Выключено: каждый знак растягивается под квадрат отдельно.";
    uniformCb.onClick = function () { markStale(); };

    // ================= ПРАВАЯ КОЛОНКА =================

    var platePanel = colR.add("panel", undefined, "ПОДЛОЖКА И ОБВОДКА");
    platePanel.orientation = "column";
    platePanel.alignChildren = ["fill", "top"];
    platePanel.margins = 9;
    platePanel.spacing = 5;

    var plateDD = platePanel.add("dropdownlist", undefined,
        ["Без подложки", "Квадрат", "Скруглённый квадрат", "Круг / капсула"]);
    plateDD.selection = state.plate;
    plateDD.onChange = function () {
        state.plate = this.selection.index;
        markStale();
    };

    var radGrp = platePanel.add("group");
    radGrp.orientation = "row";
    radGrp.add("statictext", undefined, "Скругление");
    var radSl = radGrp.add("slider", undefined, state.radius, 0, 100);
    radSl.preferredSize = [85, 20];
    var radVal = radGrp.add("statictext", undefined, state.radius + "%");
    radVal.preferredSize = [38, 15];
    radSl.onChanging = function () {
        state.radius = Math.round(this.value);
        radVal.text = state.radius + "%";
        markStale();
    };

    var strokeGrp = platePanel.add("group");
    strokeGrp.orientation = "row";
    var strokeCb = strokeGrp.add("checkbox", undefined, "Обводка знака");
    strokeCb.value = state.strokeOn;
    var strokeSl = strokeGrp.add("slider", undefined, state.strokeW, 1, 10);
    strokeSl.preferredSize = [60, 20];
    var strokeVal = strokeGrp.add("statictext", undefined, state.strokeW + " px");
    strokeVal.preferredSize = [36, 15];
    strokeCb.onClick = function () {
        state.strokeOn = this.value;
        markStale();
    };
    strokeSl.onChanging = function () {
        state.strokeW = Math.round(this.value);
        strokeVal.text = state.strokeW + " px";
        markStale();
    };

    var plateStrokeCb = platePanel.add("checkbox", undefined, "Обводка подложки");
    plateStrokeCb.value = state.plateStrokeOn;
    plateStrokeCb.onClick = function () {
        state.plateStrokeOn = this.value;
        markStale();
    };

    // --- анимация баннеров (без изменения размеров)
    var fxPanel = colR.add("panel", undefined, "АНИМАЦИЯ БАННЕРОВ");
    fxPanel.orientation = "row";
    fxPanel.margins = 9;
    fxPanel.spacing = 8;

    var fxSweep = fxPanel.add("checkbox", undefined, "Light sweep");
    var fxFloat = fxPanel.add("checkbox", undefined, "Плавание");
    var fxSway = fxPanel.add("checkbox", undefined, "Качание");
    fxSweep.helpTip = "Блик слева направо (CC Light Sweep). В превью виден на середине прохода.";
    fxFloat.helpTip = "Лёгкое покачивание текста по вертикали, ±2.5 px.";
    fxSway.helpTip = "Едва заметное качание текста, ±1.2 градуса.";
    fxSweep.onClick = fxFloat.onClick = fxSway.onClick = function () { markStale(); };

    // --- наборы
    var setPanel = colR.add("panel", undefined, "НАБОР");
    setPanel.orientation = "column";
    setPanel.alignChildren = ["fill", "top"];
    setPanel.margins = 9;
    setPanel.spacing = 4;

    var cbRow1 = setPanel.add("group");
    var cbRU = cbRow1.add("checkbox", undefined, "RU А-Я");
    cbRU.value = true;
    var cbEN = cbRow1.add("checkbox", undefined, "EN A-Z");
    cbEN.value = true;
    var cbRow2 = setPanel.add("group");
    var cbNum = cbRow2.add("checkbox", undefined, "Цифры 0-9");
    cbNum.value = true;
    var cbSym = cbRow2.add("checkbox", undefined, "Символы");
    cbSym.value = true;
    var symField = setPanel.add("edittext", undefined, SYM_DEFAULT);

    // --- баннеры
    var bnrPanel = colR.add("panel", undefined, "БАННЕРЫ");
    bnrPanel.orientation = "column";
    bnrPanel.alignChildren = ["fill", "top"];
    bnrPanel.margins = 9;
    bnrPanel.spacing = 4;
    var bnrField = bnrPanel.add("edittext", undefined, "", { multiline: true, scrolling: true });
    bnrField.preferredSize = [190, 50];
    bnrField.onChanging = function () { markStale(); };
    bnrPanel.add("statictext", undefined, "Одна фраза на строку.");

    // ================= ПРЕВЬЮ (реальный рендер AE) =================

    var prevPanel = win.add("panel", undefined, "ПРЕВЬЮ");
    prevPanel.orientation = "column";
    prevPanel.alignChildren = ["fill", "top"];
    prevPanel.margins = 9;
    prevPanel.spacing = 5;

    var PVW = 452, PVH = 118;
    var pvImage = prevPanel.add("image", undefined, undefined);
    pvImage.preferredSize = [PVW, PVH];

    var pvRow = prevPanel.add("group");
    pvRow.orientation = "row";
    pvRow.spacing = 8;
    pvRow.add("statictext", undefined, "Знак:");
    var sampleField = pvRow.add("edittext", undefined, "А");
    sampleField.preferredSize = [34, 24];
    sampleField.onChanging = function () { markStale(); };
    var refreshBtn = pvRow.add("button", undefined, "Обновить превью");
    var pvHint = pvRow.add("statictext", undefined, "Нажми «Обновить превью» — рендерит сам AE.");
    pvHint.preferredSize = [220, 15];

    function markStale() {
        pvHint.text = "Настройки изменились — обнови превью.";
    }

    function firstPhrase() {
        try {
            var lines = bnrField.text.split(/[\r\n]+/);
            for (var i = 0; i < lines.length; i++) {
                var s = lines[i].replace(/^\s+|\s+$/g, "");
                if (s.length) return s;
            }
        } catch (e) {}
        return "";
    }

    function renderPreview() {
        var cfg = readCfg();
        var proj = app.project;
        var temps = [];
        app.beginUndoGroup("DARKREC превью");
        try {
            var pv = proj.items.addComp("_dr_preview", PVW, PVH, 1, Math.max(0.5, cfg.dur), cfg.fps);
            temps.push(pv);
            pv.layers.addSolid([0.055, 0.055, 0.065], "bg", PVW, PVH, 1, pv.duration);

            // одиночный знак слева, 1:1 масштаб
            var gch = (sampleField.text || "А").charAt(0);
            var gc = proj.items.addComp("_dr_pv_glyph", 100, 100, 1, pv.duration, cfg.fps);
            temps.push(gc);
            if (cfg.plate > 0) addPlate(gc, 100, 100, cfg);
            var gt = addTextRaw(gc, gch, cfg);
            var bx = 100 * cfg.sizePct / 100;
            var pvUni = null;
            if (cfg.uniform) pvUni = computeUniform(proj, cfg, uniCharsFromCfg(cfg));
            var pvPlaced = false;
            if (pvUni) {
                placeGlyphUniform(gt, pvUni);
                var pgr = gt.sourceRectAtTime(0, false);
                if (pgr.width <= bx + 0.5 && pgr.height <= bx + 0.5) pvPlaced = true;
            }
            if (!pvPlaced) {
                fitToBox(gt, bx, bx);
                centerLayer(gt, 50, 50);
            }
            var gl = pv.layers.add(gc);
            gl.position.setValue([9 + 50, PVH / 2]);

            // баннер справа, вписан целиком
            var phrase = firstPhrase();
            if (phrase) {
                var bm = buildBannerMaster(proj, phrase, cfg, null);
                temps.push(bm.comp);
                var bl = pv.layers.add(bm.comp);
                var availW = PVW - 118 - 9;
                var availH = PVH - 10;
                var s = Math.min(1, availW / bm.W, availH / 100);
                bl.scale.setValue([s * 100, s * 100]);
                bl.position.setValue([118 + availW / 2, PVH / 2]);
            }

            // кадр на середине прохода блика — sweep виден статично
            var t = Math.max(0, Math.min(cfg.dur * 0.55, pv.duration - 1 / cfg.fps));
            pvCounter = (pvCounter + 1) % 4;
            var fl = new File(Folder.temp.fsName + "/dr_emj_pv_" + pvCounter + ".png");
            if (fl.exists) { try { fl.remove(); } catch (eR) {} }
            if (!pv.saveFrameToPng) throw new Error("saveFrameToPng недоступен — нужен AE 2023+.");
            pv.saveFrameToPng(t, fl);

            for (var i = temps.length - 1; i >= 0; i--) {
                try { temps[i].remove(); } catch (eT) {}
            }
            temps = [];

            try { pvImage.image = ScriptUI.newImage(fl.fsName); }
            catch (eI) { pvImage.image = fl.fsName; }
            pvHint.text = "Схема: " + state.palLabel;
            win.layout.layout(true);
        } catch (err) {
            for (var j = temps.length - 1; j >= 0; j--) {
                try { temps[j].remove(); } catch (eT2) {}
            }
            alert("Превью не построилось: " + err.toString());
        }
        app.endUndoGroup();
    }

    refreshBtn.onClick = renderPreview;

    // ================= НИЗ =================

    var genBtn = win.add("iconbutton", undefined, undefined, { style: "toolbutton" });
    genBtn.preferredSize = [300, 38];
    genBtn.onDraw = function () {
        var g = this.graphics;
        var w = this.size[0], h = this.size[1];
        fillRect(g, 0, 0, w, h, BRAND);
        var f = ScriptUI.newFont(g.font.name, "BOLD", 14);
        var label = "СОЗДАТЬ ПАК";
        var dim;
        try { dim = g.measureString(label, f); } catch (e) { dim = [100, 16]; }
        var dw = dim.width !== undefined ? dim.width : dim[0];
        var dh = dim.height !== undefined ? dim.height : dim[1];
        try {
            g.drawString(label, g.newPen(g.PenType.SOLID_COLOR, [1, 1, 1, 1], 1), (w - dw) / 2, (h - dh) / 2, f);
        } catch (e2) {}
    };

    var botGrp = win.add("group");
    botGrp.orientation = "row";
    botGrp.alignChildren = ["left", "center"];
    botGrp.spacing = 6;
    botGrp.add("statictext", undefined, "Сек:");
    var durF = botGrp.add("edittext", undefined, "3");
    durF.preferredSize = [30, 22];
    botGrp.add("statictext", undefined, "FPS:");
    var fpsF = botGrp.add("edittext", undefined, "30");
    fpsF.preferredSize = [30, 22];
    var gridCb = botGrp.add("checkbox", undefined, "Сетка");
    gridCb.value = true;
    var rqBtn = botGrp.add("button", undefined, "В очередь рендера");
    var pb = botGrp.add("progressbar", undefined, 0, 100);
    pb.preferredSize = [70, 6];

    var foot = win.add("statictext", undefined, "Telegram: WEBM/VP9 · 100×100 · до 3 сек · до 64 КБ");

    // ---------------------------------------------------------------- generate

    function readCfg() {
        return {
            palLabel: state.palLabel,
            colors: {
                bg1: state.colors.bg1.concat(),
                bg2: state.colors.bg2.concat(),
                fg:  state.colors.fg.concat(),
                st:  state.colors.st.concat()
            },
            grad: state.grad,
            font: currentFont(),
            sizePct: state.sizePct,
            uniform: uniformCb.value,
            plate: state.plate,
            radius: state.radius,
            stroke: state.strokeOn,
            strokeW: state.strokeW,
            plateStroke: state.plateStrokeOn,
            fxSweep: fxSweep.value,
            fxFloat: fxFloat.value,
            fxSway: fxSway.value,
            useRU: cbRU.value,
            useEN: cbEN.value,
            useNum: cbNum.value,
            useSym: cbSym.value,
            symbols: symField.text,
            banners: bnrField.text.split(/[\r\n]+/),
            dur: clamp(parseFloat(durF.text.replace(",", ".")) || 3, 0.1, 30),
            fps: clamp(parseFloat(fpsF.text) || 30, 1, 120),
            grid: gridCb.value
        };
    }

    genBtn.onClick = function () {
        var cfg = readCfg();
        if (!cfg.useRU && !cfg.useEN && !cfg.useNum && !cfg.useSym && !cfg.banners.join("").replace(/\s/g, "").length) {
            alert("Нечего создавать: выбери хотя бы один набор или введи баннер.");
            return;
        }
        app.beginUndoGroup("DARKREC EMOJIRATOR");
        try {
            lastMade = buildPack(cfg, function (done, total) {
                pb.maxvalue = total;
                pb.value = done;
                try { if (win.update) win.update(); } catch (e) {}
            });
            pb.value = 0;
            alert("Готово. Создано композиций: " + lastMade.length +
                  "\nСхема: " + cfg.palLabel +
                  "\nШрифт: " + cfg.font.label);
        } catch (err) {
            alert("Ошибка: " + err.toString() + (err.line ? ("\nстрока " + err.line) : ""));
        }
        app.endUndoGroup();
    };

    rqBtn.onClick = function () {
        if (!lastMade.length) {
            alert("Сначала создай пак.");
            return;
        }
        var n = 0;
        app.beginUndoGroup("DARKREC RQ");
        for (var i = 0; i < lastMade.length; i++) {
            try {
                app.project.renderQueue.items.add(lastMade[i]);
                n++;
            } catch (e) {}
        }
        app.endUndoGroup();
        alert("В очереди рендера: " + n + " комп.\nПоставь выходной модуль с альфой (PNG-секвенция или ProRes 4444), потом конверт в WEBM.");
    };

    win.onResizing = win.onResize = function () { this.layout.resize(); };

    if (win instanceof Window) {
        win.center();
        win.show();
    } else {
        win.layout.layout(true);
        win.layout.resize();
    }

})(this);
