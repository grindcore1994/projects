(function () {
    var root = new File($.fileName).parent.parent;
    var status = new File(root.fsName + "/work/snow-build-status.txt");
    status.open("w");
    try {
        if (app.project.numItems !== 0 || app.project.file || app.project.dirty) {
            throw new Error("After Effects has a project open. The project was left untouched.");
        }
        var dir = root.fsName + "/outputs/Kling Snow";
        var data = MASK_DATA;
        var fps = 30;
        var seconds = 301 / fps;
        function footage(name) {
            var item = app.project.importFile(new ImportOptions(new File(dir + "/Footage/" + name + ".mp4")));
            item.name = name;
            return item;
        }
        function applyMask(layer, spec) {
            var mask = layer.property("ADBE Mask Parade").addProperty("ADBE Mask Atom");
            mask.name = spec.name;
            mask.maskMode = spec.subtract ? MaskMode.SUBTRACT : MaskMode.ADD;
            mask.property("ADBE Mask Feather").setValue(spec.subtract ? [6, 6] : [3, 3]);
            var path = mask.property("ADBE Mask Shape");
            for (var k = 0; k < spec.points.length; k++) {
                var outline = new Shape();
                var vertices = [], tangents = [];
                for (var p = 0; p < spec.points[k].length; p++) {
                    var pair = spec.points[k][p];
                    vertices.push([pair[0]*2, pair[1]*2]);
                    tangents.push([0, 0]);
                }
                outline.vertices = vertices;
                outline.inTangents = tangents;
                outline.outTangents = tangents;
                outline.closed = true;
                path.setValueAtTime(k, outline);
            }
        }
        var shot = footage("Source");
        var snow = footage("Snow");
        var comp = app.project.items.addComp("Kling | Snow outside", 1080, 1080, 1, seconds, fps);
        comp.layers.add(shot).audioEnabled = false;
        var overlay = comp.layers.add(snow);
        overlay.name = "Snow outside | Window masks";
        overlay.blendingMode = BlendingMode.SCREEN;
        for (var m = 0; m < data.length; m++) {
            applyMask(overlay, data[m]);
        }
        comp.time = 7.5;
        var queueItem = app.project.renderQueue.items.add(comp);
        var output = queueItem.outputModule(1);
        var templates = output.templates;
        status.writeln("Templates: " + templates.join(", "));
        for (var i = 0; i < templates.length; i++) {
            if (templates[i] === "High Quality") {
                output.applyTemplate(templates[i]);
                break;
            }
        }
        output.file = new File(root.fsName + "/work/Kling_snow_master.mov");
        status.writeln("Output: " + output.file.fsName);
        var project = new File(dir + "/Kling Snow.aep");
        app.project.save(project);
        status.writeln("Saved: " + project.fsName);
        comp.openInViewer();
        status.writeln("Ready");
    } catch (error) {
        status.writeln("Error: " + error.toString() + " line " + error.line);
    } finally {
        status.close();
    }
})();
