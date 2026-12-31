#target aftereffects
#targetengine "telegramEmojiTilerPanel_v3"

(function telegramEmojiTiler(thisObj) {
    var SCRIPT_NAME = "darkrec.io - Telegram Emoji Tiler";
    var SOURCE_PREFIX = "[TILER] SOURCE";
    var TILE_PREFIX = "[TILER] TILE";
    var BRAND_TEXT = "darkrec.io";
    var BRAND_LOGO_FILE = "darkrec_panel_logo.png";
    var ORIGINAL_LOGO_PATH = File($.fileName).parent.fsName + "/darkrec_black.png";
    var lastPreviewName = "";

    function isComp(item) {
        return item && item instanceof CompItem;
    }

    function getActiveComp() {
        if (!app.project) {
            return null;
        }
        return isComp(app.project.activeItem) ? app.project.activeItem : null;
    }

    function pad(num, size) {
        var s = String(num);
        while (s.length < size) {
            s = "0" + s;
        }
        return s;
    }

    function startsWith(text, prefix) {
        return text && text.indexOf(prefix) === 0;
    }

    function safeName(name) {
        return String(name).replace(/[\\\/:\*\?"<>\|]/g, "_");
    }

    function parsePositiveInteger(field, label) {
        var value = parseInt(field.text, 10);
        if (isNaN(value) || value <= 0) {
            throw new Error(label + " должен быть положительным числом.");
        }
        return value;
    }

    function getScriptFolder() {
        try {
            if (typeof $ !== "undefined" && $.fileName) {
                return File($.fileName).parent;
            }
        } catch (e) {}
        return null;
    }

    function resolveBrandLogoFile() {
        var scriptFolder = getScriptFolder();
        var candidates = [];
        var i;

        if (scriptFolder) {
            candidates.push(File(scriptFolder.fsName + "/" + BRAND_LOGO_FILE));
        }
        candidates.push(File(ORIGINAL_LOGO_PATH));

        for (i = 0; i < candidates.length; i += 1) {
            try {
                if (candidates[i] && candidates[i].exists) {
                    return candidates[i];
                }
            } catch (e) {}
        }
        return null;
    }

    function setControlBackground(control, rgba) {
        try {
            control.graphics.backgroundColor = control.graphics.newBrush(
                control.graphics.BrushType.SOLID_COLOR,
                rgba
            );
        } catch (e) {}
    }

    function setTextStyle(control, rgba, fontSize, isBold) {
        try {
            control.graphics.foregroundColor = control.graphics.newPen(
                control.graphics.PenType.SOLID_COLOR,
                rgba,
                1
            );
        } catch (e1) {}

        try {
            control.graphics.font = ScriptUI.newFont(
                "Arial",
                isBold ? ScriptUI.FontStyle.BOLD : ScriptUI.FontStyle.REGULAR,
                fontSize
            );
        } catch (e2) {}
    }

    function addBrandBanner(parent) {
        var banner = parent.add("group");
        banner.orientation = "row";
        banner.alignChildren = ["left", "center"];
        banner.alignment = ["fill", "top"];
        banner.spacing = 10;
        banner.margins = [10, 8, 10, 8];
        banner.preferredSize = [420, 58];
        setControlBackground(banner, [0, 0, 0, 1]);

        var logoFallback = banner.add("statictext", undefined, "DR");
        logoFallback.characters = 3;
        setTextStyle(logoFallback, [1, 1, 1, 1], 22, true);

        var textGroup = banner.add("group");
        textGroup.orientation = "column";
        textGroup.alignChildren = ["left", "center"];
        textGroup.spacing = 0;

        var brand = textGroup.add("statictext", undefined, BRAND_TEXT);
        brand.characters = 18;
        setTextStyle(brand, [1, 1, 1, 1], 22, true);

        var toolName = textGroup.add("statictext", undefined, "Telegram Emoji Tiler");
        toolName.characters = 28;
        setTextStyle(toolName, [0.65, 0.65, 0.65, 1], 10, false);

        return banner;
    }

    function getOrCreateFolder(name, parentFolder) {
        var i;
        for (i = 1; i <= app.project.numItems; i += 1) {
            var item = app.project.item(i);
            if (item instanceof FolderItem && item.name === name) {
                return item;
            }
        }

        var folder = app.project.items.addFolder(name);
        if (parentFolder) {
            folder.parentFolder = parentFolder;
        }
        return folder;
    }

    function findItemByName(name) {
        var i;
        if (!name) {
            return null;
        }
        for (i = 1; i <= app.project.numItems; i += 1) {
            if (app.project.item(i).name === name) {
                return app.project.item(i);
            }
        }
        return null;
    }

    function uniqueCompName(baseName) {
        var name = baseName;
        var suffix = 2;
        while (findItemByName(name)) {
            name = baseName + "_" + pad(suffix, 2);
            suffix += 1;
        }
        return name;
    }

    function copyCompSettings(fromComp, toComp) {
        try { toComp.bgColor = fromComp.bgColor; } catch (e1) {}
        try { toComp.dropFrame = fromComp.dropFrame; } catch (e2) {}
        try { toComp.displayStartTime = fromComp.displayStartTime; } catch (e3) {}
        try { toComp.motionBlur = fromComp.motionBlur; } catch (e4) {}
        try { toComp.draft3d = fromComp.draft3d; } catch (e5) {}
        try { toComp.frameBlending = fromComp.frameBlending; } catch (e6) {}
        try { toComp.preserveNestedFrameRate = fromComp.preserveNestedFrameRate; } catch (e7) {}
        try { toComp.preserveNestedResolution = fromComp.preserveNestedResolution; } catch (e8) {}
        try { toComp.renderer = fromComp.renderer; } catch (e9) {}
        try { toComp.shutterAngle = fromComp.shutterAngle; } catch (e10) {}
        try { toComp.shutterPhase = fromComp.shutterPhase; } catch (e11) {}
        try { toComp.workAreaStart = fromComp.workAreaStart; } catch (e12) {}
        try { toComp.workAreaDuration = fromComp.workAreaDuration; } catch (e13) {}
    }

    function getGrid(areaW, areaH, tileW, tileH, includePartial) {
        var cols = includePartial ? Math.ceil(areaW / tileW) : Math.floor(areaW / tileW);
        var rows = includePartial ? Math.ceil(areaH / tileH) : Math.floor(areaH / tileH);
        if (cols < 1 || rows < 1) {
            throw new Error("Размер области меньше размера тайла. Уменьши тайл или увеличь область.");
        }
        return {
            cols: cols,
            rows: rows,
            width: cols * tileW,
            height: rows * tileH,
            count: cols * rows
        };
    }

    function makeTileId(row, col, cols) {
        return ((row - 1) * cols) + col;
    }

    function getTileInfo(index, cols, tileW, tileH) {
        var row = Math.floor((index - 1) / cols) + 1;
        var col = ((index - 1) % cols) + 1;
        return {
            index: index,
            row: row,
            col: col,
            x: (col - 1) * tileW,
            y: (row - 1) * tileH
        };
    }

    function findSourceLayer(previewComp) {
        var i;
        for (i = 1; i <= previewComp.numLayers; i += 1) {
            var layer = previewComp.layer(i);
            if (startsWith(layer.name, SOURCE_PREFIX) && layer.source && isComp(layer.source)) {
                return layer;
            }
        }
        return null;
    }

    function findPreviewComp() {
        var byName = findItemByName(lastPreviewName);
        var activeComp = getActiveComp();

        if (isComp(byName) && findSourceLayer(byName)) {
            return byName;
        }
        if (isComp(activeComp) && findSourceLayer(activeComp)) {
            return activeComp;
        }
        return null;
    }

    function readPreviewMeta(previewComp) {
        var comment = previewComp && previewComp.comment ? previewComp.comment : "";
        var tileWMatch = comment.match(/tileW=(\d+)/);
        var tileHMatch = comment.match(/tileH=(\d+)/);
        var colsMatch = comment.match(/cols=(\d+)/);
        var rowsMatch = comment.match(/rows=(\d+)/);

        return {
            tileW: tileWMatch ? parseInt(tileWMatch[1], 10) : null,
            tileH: tileHMatch ? parseInt(tileHMatch[1], 10) : null,
            cols: colsMatch ? parseInt(colsMatch[1], 10) : null,
            rows: rowsMatch ? parseInt(rowsMatch[1], 10) : null
        };
    }

    function removeGeneratedPreviewLayers(comp) {
        var i;
        for (i = comp.numLayers; i >= 1; i -= 1) {
            var layer = comp.layer(i);
            if (startsWith(layer.name, TILE_PREFIX)) {
                layer.remove();
            }
        }
    }

    function addTileSelector(comp, name, x, y, tileW, tileH, index, row, col) {
        var selector;

        try {
            selector = comp.layers.addShape();
            selector.name = name;

            var contents = selector.property("ADBE Root Vectors Group");
            var group = contents.addProperty("ADBE Vector Group");
            group.name = "tile bounds";

            var vectors = group.property("ADBE Vectors Group");
            var rect = vectors.addProperty("ADBE Vector Shape - Rect");
            rect.property("ADBE Vector Rect Size").setValue([tileW, tileH]);
            rect.property("ADBE Vector Rect Position").setValue([0, 0]);

            var fill = vectors.addProperty("ADBE Vector Graphic - Fill");
            fill.property("ADBE Vector Fill Color").setValue([1, 1, 1]);
            fill.property("ADBE Vector Fill Opacity").setValue(3);

            var stroke = vectors.addProperty("ADBE Vector Graphic - Stroke");
            stroke.property("ADBE Vector Stroke Color").setValue([0, 0.9, 1]);
            stroke.property("ADBE Vector Stroke Opacity").setValue(90);
            stroke.property("ADBE Vector Stroke Width").setValue(1);
        } catch (shapeError) {
            selector = comp.layers.addSolid([1, 1, 1], name, tileW, tileH, comp.pixelAspect, comp.duration);
            selector.property("ADBE Transform Group").property("ADBE Opacity").setValue(4);
        }

        selector.property("ADBE Transform Group").property("ADBE Position").setValue([x + tileW / 2, y + tileH / 2]);
        try { selector.guideLayer = true; } catch (e1) {}
        try { selector.label = 9; } catch (e2) {}
        selector.comment = "tileIndex=" + index + ";row=" + row + ";col=" + col;
        return selector;
    }

    function buildPreview(sourceComp, areaW, areaH, tileW, tileH, includePartial) {
        var grid = getGrid(areaW, areaH, tileW, tileH, includePartial);
        var previewNameBase = safeName(sourceComp.name) + "_TILER_PREVIEW_" + tileW + "x" + tileH;
        var preview = findItemByName(lastPreviewName);
        var sourceLayer;
        var row;
        var col;
        var index;
        var x;
        var y;

        if (!isComp(preview) || !findSourceLayer(preview)) {
            preview = app.project.items.addComp(
                uniqueCompName(previewNameBase),
                grid.width,
                grid.height,
                sourceComp.pixelAspect,
                sourceComp.duration,
                sourceComp.frameRate
            );
            preview.parentFolder = sourceComp.parentFolder;
            copyCompSettings(sourceComp, preview);
            sourceLayer = preview.layers.add(sourceComp);
            sourceLayer.name = SOURCE_PREFIX + " - move / scale me";
            sourceLayer.property("ADBE Transform Group").property("ADBE Position").setValue([
                sourceComp.width / 2,
                sourceComp.height / 2
            ]);
        } else {
            if (preview.width !== grid.width || preview.height !== grid.height) {
                preview.width = grid.width;
                preview.height = grid.height;
            }
            sourceLayer = findSourceLayer(preview);
        }

        preview.comment = (
            "Created by " + SCRIPT_NAME +
            "; tileW=" + tileW +
            "; tileH=" + tileH +
            "; cols=" + grid.cols +
            "; rows=" + grid.rows +
            ". Select [TILER] TILE layers to render only chosen cells."
        );
        preview.duration = sourceComp.duration;
        preview.frameRate = sourceComp.frameRate;
        preview.pixelAspect = sourceComp.pixelAspect;
        preview.workAreaStart = sourceComp.workAreaStart;
        preview.workAreaDuration = sourceComp.workAreaDuration;

        removeGeneratedPreviewLayers(preview);

        for (row = 1; row <= grid.rows; row += 1) {
            for (col = 1; col <= grid.cols; col += 1) {
                index = makeTileId(row, col, grid.cols);
                x = (col - 1) * tileW;
                y = (row - 1) * tileH;
                addTileSelector(
                    preview,
                    TILE_PREFIX + " " + pad(index, 3) + " r" + pad(row, 2) + " c" + pad(col, 2),
                    x,
                    y,
                    tileW,
                    tileH,
                    index,
                    row,
                    col
                );
            }
        }

        sourceLayer.moveToEnd();
        lastPreviewName = preview.name;
        preview.openInViewer();

        return preview;
    }

    function parseTileIndexFromLayerName(name) {
        var match = name.match(/\[TILER\]\sTILE\s+(\d+)/);
        if (match && match.length > 1) {
            return parseInt(match[1], 10);
        }
        return null;
    }

    function selectedTileIndicesFromPreview(previewComp) {
        var selected = previewComp.selectedLayers;
        var result = [];
        var seen = {};
        var i;
        for (i = 0; i < selected.length; i += 1) {
            var index = parseTileIndexFromLayerName(selected[i].name);
            if (index && !seen[index]) {
                seen[index] = true;
                result.push(index);
            }
        }
        return result;
    }

    function parseCustomSelection(text, cols, rows) {
        var cleaned = String(text || "").replace(/\s+/g, "");
        var parts;
        var result = [];
        var seen = {};
        var i;

        function addIndex(index) {
            if (index >= 1 && index <= cols * rows && !seen[index]) {
                seen[index] = true;
                result.push(index);
            }
        }

        if (!cleaned) {
            return result;
        }

        parts = cleaned.split(",");
        for (i = 0; i < parts.length; i += 1) {
            var part = parts[i];
            var range = part.match(/^(\d+)-(\d+)$/);
            var rowCol = part.match(/^r(\d+)c(\d+)$/i);
            var plain = part.match(/^\d+$/);

            if (range) {
                var a = parseInt(range[1], 10);
                var b = parseInt(range[2], 10);
                var step = a <= b ? 1 : -1;
                var n;
                for (n = a; n !== b + step; n += step) {
                    addIndex(n);
                }
            } else if (rowCol) {
                var row = parseInt(rowCol[1], 10);
                var col = parseInt(rowCol[2], 10);
                if (row >= 1 && row <= rows && col >= 1 && col <= cols) {
                    addIndex(makeTileId(row, col, cols));
                }
            } else if (plain) {
                addIndex(parseInt(part, 10));
            } else {
                throw new Error("Не понял выбор тайлов: " + part + ". Примеры: 1,2,5-9,r2c3.");
            }
        }

        return result;
    }

    function setPositionWithOffset(layer, offsetX, offsetY) {
        var transform = layer.property("ADBE Transform Group");
        var position = transform.property("ADBE Position");
        var i;

        function shifted(value) {
            var v = value instanceof Array ? value.slice(0) : [value, 0];
            if (v.length >= 2) {
                v[0] = v[0] - offsetX;
                v[1] = v[1] - offsetY;
            }
            return v;
        }

        if (position.numKeys && position.numKeys > 0) {
            for (i = 1; i <= position.numKeys; i += 1) {
                position.setValueAtKey(i, shifted(position.keyValue(i)));
            }
        } else {
            position.setValue(shifted(position.value));
        }
    }

    function addCompToRenderQueue(comp, sourceComp) {
        var rqItem = app.project.renderQueue.items.add(comp);
        try { rqItem.timeSpanStart = sourceComp.workAreaStart; } catch (e1) {}
        try { rqItem.timeSpanDuration = sourceComp.workAreaDuration; } catch (e2) {}
        return rqItem;
    }

    function createTiles(previewComp, tileW, tileH, includePartial, selectionMode, customSelection, addToQueue) {
        var sourceLayer = findSourceLayer(previewComp);
        if (!sourceLayer) {
            throw new Error("В preview-композиции не найден слой исходника. Сначала создай preview.");
        }

        var sourceComp = sourceLayer.source;
        var grid = getGrid(previewComp.width, previewComp.height, tileW, tileH, includePartial);
        var indices = [];
        var i;

        if (selectionMode === "all") {
            for (i = 1; i <= grid.count; i += 1) {
                indices.push(i);
            }
        } else if (selectionMode === "selected") {
            indices = selectedTileIndicesFromPreview(previewComp);
            if (indices.length === 0) {
                throw new Error("В preview-композиции не выбраны слои тайлов. Выдели слои [TILER] TILE или выбери режим Все тайлы.");
            }
        } else {
            indices = parseCustomSelection(customSelection, grid.cols, grid.rows);
            if (indices.length === 0) {
                throw new Error("Список выбранных тайлов пуст.");
            }
        }

        var folderName = safeName(sourceComp.name) + "_tiles_" + tileW + "x" + tileH;
        var folder = getOrCreateFolder(folderName, sourceComp.parentFolder);
        var created = [];

        for (i = 0; i < indices.length; i += 1) {
            var info = getTileInfo(indices[i], grid.cols, tileW, tileH);
            var compName = uniqueCompName(
                safeName(sourceComp.name) + "_" + pad(info.index, 3) + "_r" + pad(info.row, 2) + "_c" + pad(info.col, 2)
            );
            var tileComp = app.project.items.addComp(
                compName,
                tileW,
                tileH,
                sourceComp.pixelAspect,
                sourceComp.duration,
                sourceComp.frameRate
            );
            tileComp.parentFolder = folder;
            copyCompSettings(previewComp, tileComp);
            tileComp.width = tileW;
            tileComp.height = tileH;

            sourceLayer.copyToComp(tileComp);
            var copiedLayer = tileComp.layer(1);
            setPositionWithOffset(copiedLayer, info.x, info.y);
            copiedLayer.name = sourceComp.name + " crop r" + pad(info.row, 2) + " c" + pad(info.col, 2);

            if (addToQueue) {
                addCompToRenderQueue(tileComp, previewComp);
            }
            created.push(tileComp);
        }

        return {
            folder: folder,
            count: created.length,
            cols: grid.cols,
            rows: grid.rows,
            renderQueued: addToQueue
        };
    }

    function buildUI(thisObj) {
        var isPanel = false;
        try {
            isPanel = (typeof Panel !== "undefined" && thisObj instanceof Panel);
        } catch (e) {
            isPanel = false;
        }

        var win = isPanel
            ? thisObj
            : new Window("palette", SCRIPT_NAME, undefined, { resizeable: true });

        win.orientation = "column";
        win.alignChildren = ["fill", "top"];
        win.spacing = 8;
        win.margins = 12;
        win.minimumSize = [360, 520];
        win.preferredSize = [460, 720];

        addBrandBanner(win);

        var sourcePanel = win.add("panel", undefined, "Источник и область");
        sourcePanel.orientation = "column";
        sourcePanel.alignChildren = ["fill", "top"];
        sourcePanel.margins = 10;

        var sourceInfo = sourcePanel.add("statictext", undefined, "Активная композиция: -");
        sourceInfo.characters = 44;

        var sourceButtons = sourcePanel.add("group");
        sourceButtons.orientation = "row";
        var refreshButton = sourceButtons.add("button", undefined, "Обновить");

        var areaGroup = sourcePanel.add("group");
        areaGroup.orientation = "row";
        areaGroup.add("statictext", undefined, "Область:");
        var areaWidthField = areaGroup.add("edittext", undefined, "1000");
        areaWidthField.characters = 6;
        areaGroup.add("statictext", undefined, "x");
        var areaHeightField = areaGroup.add("edittext", undefined, "500");
        areaHeightField.characters = 6;
        var useSourceSizeButton = areaGroup.add("button", undefined, "= исходник");

        var tilePanel = win.add("panel", undefined, "Размер маленьких композиций");
        tilePanel.orientation = "column";
        tilePanel.alignChildren = ["fill", "top"];
        tilePanel.margins = 10;

        var presetGroup = tilePanel.add("group");
        presetGroup.orientation = "row";
        presetGroup.add("statictext", undefined, "Пресет:");
        var presetDropdown = presetGroup.add("dropdownlist", undefined, [
            "100 x 100",
            "128 x 128",
            "256 x 256",
            "512 x 512",
            "Свой размер"
        ]);
        presetDropdown.selection = 0;

        var tileSizeGroup = tilePanel.add("group");
        tileSizeGroup.orientation = "row";
        tileSizeGroup.add("statictext", undefined, "Тайл:");
        var tileWidthField = tileSizeGroup.add("edittext", undefined, "100");
        tileWidthField.characters = 6;
        tileSizeGroup.add("statictext", undefined, "x");
        var tileHeightField = tileSizeGroup.add("edittext", undefined, "100");
        tileHeightField.characters = 6;
        var includePartialCheckbox = tileSizeGroup.add("checkbox", undefined, "добавлять неполные края");
        includePartialCheckbox.value = true;

        var previewPanel = win.add("panel", undefined, "Preview-сцена");
        previewPanel.orientation = "column";
        previewPanel.alignChildren = ["fill", "top"];
        previewPanel.margins = 10;

        var previewNameText = previewPanel.add("statictext", undefined, "Preview: -");
        previewNameText.characters = 44;
        var makePreviewButton = previewPanel.add("button", undefined, "Создать / обновить preview с сеткой");
        var hint = previewPanel.add(
            "statictext",
            undefined,
            "В preview двигай и скейль слой [TILER] SOURCE. Для выборочного рендера выделяй слои [TILER] TILE.",
            { multiline: true }
        );
        hint.characters = 46;

        var selectionPanel = win.add("panel", undefined, "Что создавать / отправлять в Render Queue");
        selectionPanel.orientation = "column";
        selectionPanel.alignChildren = ["fill", "top"];
        selectionPanel.margins = 10;

        var allRadio = selectionPanel.add("radiobutton", undefined, "Все тайлы");
        var selectedRadio = selectionPanel.add("radiobutton", undefined, "Только выделенные [TILER] TILE слои в preview");
        var customRadio = selectionPanel.add("radiobutton", undefined, "По списку");
        allRadio.value = true;

        var customField = selectionPanel.add("edittext", undefined, "1,2,5-8,r2c3");
        customField.characters = 42;
        customField.enabled = false;

        var renderQueueCheckbox = selectionPanel.add("checkbox", undefined, "Сразу добавить созданные композиции в Render Queue");
        renderQueueCheckbox.value = true;

        var createButton = win.add("button", undefined, "Создать выбранные тайлы");

        function applyPreset() {
            var text = presetDropdown.selection ? presetDropdown.selection.text : "100 x 100";
            var isCustom = text === "Свой размер";
            tileWidthField.enabled = isCustom;
            tileHeightField.enabled = isCustom;

            if (!isCustom) {
                var parts = text.split("x");
                tileWidthField.text = String(parseInt(parts[0], 10));
                tileHeightField.text = String(parseInt(parts[1], 10));
            }
        }

        function updateSourceInfo() {
            var comp = getActiveComp();
            if (comp) {
                sourceInfo.text = "Активная композиция: " + comp.name + " - " + comp.width + "x" + comp.height;
                areaWidthField.text = String(comp.width);
                areaHeightField.text = String(comp.height);
            } else {
                sourceInfo.text = "Активная композиция: -";
            }

            var preview = findPreviewComp();
            if (preview) {
                previewNameText.text = "Preview: " + preview.name + " - " + preview.width + "x" + preview.height;
            }
        }

        function currentSelectionMode() {
            if (selectedRadio.value) {
                return "selected";
            }
            if (customRadio.value) {
                return "custom";
            }
            return "all";
        }

        refreshButton.onClick = updateSourceInfo;
        useSourceSizeButton.onClick = function () {
            var comp = getActiveComp();
            if (!comp) {
                alert("Открой или выбери исходную композицию.");
                return;
            }
            areaWidthField.text = String(comp.width);
            areaHeightField.text = String(comp.height);
        };

        presetDropdown.onChange = applyPreset;
        customRadio.onClick = function () { customField.enabled = true; };
        allRadio.onClick = function () { customField.enabled = false; };
        selectedRadio.onClick = function () { customField.enabled = false; };

        makePreviewButton.onClick = function () {
            var sourceComp = getActiveComp();
            if (!sourceComp || findSourceLayer(sourceComp)) {
                alert("Выбери исходную композицию, а не уже созданный preview.");
                return;
            }

            app.beginUndoGroup(SCRIPT_NAME + " - create preview");
            try {
                var areaW = parsePositiveInteger(areaWidthField, "Ширина области");
                var areaH = parsePositiveInteger(areaHeightField, "Высота области");
                var tileW = parsePositiveInteger(tileWidthField, "Ширина тайла");
                var tileH = parsePositiveInteger(tileHeightField, "Высота тайла");
                var preview = buildPreview(sourceComp, areaW, areaH, tileW, tileH, includePartialCheckbox.value);
                previewNameText.text = "Preview: " + preview.name + " - " + preview.width + "x" + preview.height;
            } catch (err) {
                alert(err.message);
            } finally {
                app.endUndoGroup();
            }
        };

        createButton.onClick = function () {
            var preview = findPreviewComp();
            if (!preview) {
                alert("Сначала создай preview-композицию с сеткой.");
                return;
            }

            app.beginUndoGroup(SCRIPT_NAME + " - create tiles");
            try {
                var tileW = parsePositiveInteger(tileWidthField, "Ширина тайла");
                var tileH = parsePositiveInteger(tileHeightField, "Высота тайла");
                var meta = readPreviewMeta(preview);

                if (
                    meta.tileW &&
                    meta.tileH &&
                    (meta.tileW !== tileW || meta.tileH !== tileH)
                ) {
                    throw new Error(
                        "Размер тайла в preview: " + meta.tileW + "x" + meta.tileH +
                        ", а в панели сейчас: " + tileW + "x" + tileH + ".\n" +
                        "Поставь такой же размер или пересоздай preview."
                    );
                }

                var result = createTiles(
                    preview,
                    tileW,
                    tileH,
                    includePartialCheckbox.value,
                    currentSelectionMode(),
                    customField.text,
                    renderQueueCheckbox.value
                );
                alert(
                    "Готово: создано " + result.count + " композиций.\n" +
                    "Сетка: " + result.cols + "x" + result.rows + ".\n" +
                    "Папка: " + result.folder.name + "." +
                    (result.renderQueued ? "\nДобавлено в Render Queue." : "")
                );
            } catch (err) {
                alert(err.message);
            } finally {
                app.endUndoGroup();
            }
        };

        applyPreset();
        updateSourceInfo();

        win.onResizing = win.onResize = function () {
            try {
                this.layout.resize();
            } catch (e) {}
        };

        try {
            win.layout.layout(true);
            win.layout.resize();
        } catch (layoutError) {}

        return win;
    }

    try {
        var ui = buildUI(thisObj);
        if (typeof Window !== "undefined" && ui instanceof Window) {
            ui.center();
            ui.show();
        } else {
            try {
                ui.layout.layout(true);
                ui.layout.resize();
            } catch (panelLayoutError) {}
        }
    } catch (fatalError) {
        alert(SCRIPT_NAME + "\n\nОшибка запуска:\n" + fatalError.toString());
    }
})(this);
