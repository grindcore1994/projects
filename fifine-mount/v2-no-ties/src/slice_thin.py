#!/usr/bin/env python3
"""Build a one-plate Anycubic project, then reopen and slice it offline.

python3 src/slice_project.py --out Test.3mf --material 'PLA Silk' --layer 0.12 part.stl

Requires the macOS AnycubicSlicerNext application. No Python packages needed.
Only the editable project is copied to --out. Each run keeps its logs, profiles,
verification archive and G-code in a separate directory under ~/.cache.
"""
import argparse
import datetime
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import xml.etree.ElementTree as ET
import zipfile


APP = Path("/Applications/AnycubicSlicerNext.app/Contents")
CLI = APP / "MacOS/AnycubicSlicerNext"
PROFILES = APP / "Resources/profiles/Anycubic"
MACHINE = "Anycubic Kobra X 0.4 nozzle"
SETTINGS = "Metadata/project_settings.config"
CACHE = Path.home() / ".cache/fifine-kobra/slice-dev"


def require(condition, reason):
    if not condition:
        raise RuntimeError(reason)


def prepare(work, layer, material):
    process = f"{layer:.2f}mm Standard @{MACHINE}"
    filament = f"Anycubic {material} @{MACHINE}"
    fine = layer == 0.12
    process_options = dict(
        wall_loops="2", top_shell_layers="3", bottom_shell_layers="3",
        top_shell_thickness="0", bottom_shell_thickness="0",
        sparse_infill_density="100%" if fine else "10%",
        sparse_infill_pattern="rectilinear" if fine else "gyroid",
        outer_wall_speed="60" if fine else "120",
        inner_wall_speed="150" if fine else "250",
        brim_type="no_brim", enable_support="0", raft_layers="0",
        skirt_loops="0", enable_prime_tower="0",
    )
    if fine:
        process_options["internal_solid_infill_pattern"] = "rectilinear"
    filament_options = {}
    if material in ("PLA Silk", "PLA Matte", "PETG"):
        for plate in ("textured", "hot"):
            for suffix in ("", "_initial_layer"):
                filament_options[f"{plate}_plate_temp{suffix}"] = ["65" if material == "PETG" else "55"]

    changes = []
    for kind, name, options in (("process", process, process_options),
                                ("filament", filament, filament_options)):
        base = json.loads((PROFILES / kind / f"{name}.json").read_bytes())
        require(not base.get("inherits"), f"Incomplete system profile: {name}")
        changes.append(";".join(sorted(k for k in options if options[k] != base.get(k))))
        base.update(options)
        (work / f"{kind}.json").write_text(json.dumps(base, indent=2))

    expected = dict(process_options, **filament_options,
                    printer_settings_id=MACHINE, print_settings_id=process,
                    nozzle_diameter=["0.4"], filament_settings_id=[filament],
                    printer_model="Anycubic Kobra X", layer_height=str(layer))
    return expected, changes + [""]


def editable_project(work, changes):
    # CLI marks a modified preset as stock when loading a full JSON profile.
    # Record the individual overrides for readers that refresh system presets.
    with zipfile.ZipFile(work / "raw.3mf") as source, \
            zipfile.ZipFile(work / "project.3mf", "w", zipfile.ZIP_DEFLATED) as out:
        for entry in source.namelist():
            require(".gcode" not in entry.lower(), "Unexpected G-code in editable project")
            data = source.read(entry)
            if entry == SETTINGS:
                config = json.loads(data)
                config["different_settings_to_system"] = changes
                data = json.dumps(config, indent=4).encode()
            elif entry == "_rels/.rels":
                # The headless exporter may reference previews it never wrote.
                refs = ET.fromstring(data)
                ET.register_namespace("", "http://schemas.openxmlformats.org/package/2006/relationships")
                for ref in list(refs):
                    target = ref.get("Target").lstrip("/")
                    if target.endswith(".png") and target not in source.namelist():
                        refs.remove(ref)
                data = ET.tostring(refs, encoding="utf-8", xml_declaration=True)
            out.writestr(entry, data)


def check_project(archive, expected, count):
    config = json.loads(archive.read(SETTINGS))
    for key, value in expected.items():
        require(config.get(key) == value, f"3MF mismatch: {key} = {config.get(key)}, expected {value}")
    model = ET.fromstring(archive.read("3D/3dmodel.model"))
    items = model.findall("./{*}build/{*}item")
    require(len(items) == count, "3MF item count changed")
    for item in items + model.findall(".//{*}component"):
        require(item.get("printable", "1") == "1", "Non-printable object")
        if "transform" in item.attrib:
            linear = list(map(float, item.get("transform").split()[:9]))
            # XY packing can rotate about Z even when auto-orient is off.
            a,b,c,d,e,f,g,h,i = linear
            require(max(map(abs, [a-e,b+d,c,f,g,h,i-1,a*a+b*b-1])) < 1e-5,
                    "Object tilted or scaled")
    meta = ET.fromstring(archive.read("Metadata/model_settings.config"))
    require(len(meta.findall("plate")) == 1 and len(meta.findall("plate/model_instance")) == count,
            "Objects do not fit on a single build plate")
    return config


def verify(work, expected, count):
    with zipfile.ZipFile(work / "verified.3mf") as archive:
        config = check_project(archive, expected, count)
        report = ET.fromstring(archive.read("Metadata/slice_info.config"))
        plate = report.find("plate")
        require(len(report.findall("plate")) == 1, "Expected exactly one sliced plate")
        objects = plate.findall("object")
        require(len(objects) == count and all(obj.get("skipped") == "false" for obj in objects),
                "Some objects were omitted from the toolpath")
        info = {node.get("key"): node.get("value") for node in plate.findall("metadata")}
        require(info["outside"] == info["support_used"] == "false", "Outside plate or support used")
        warnings = [node.attrib for node in report.iter("warning")]
    # Read the actual machine toolpath as well as the slicer's XML summary.
    path = work / "plate_1.gcode"
    with path.open("rb") as file:
        header = file.read(4096).decode(errors="replace")
        file.seek(max(0, path.stat().st_size - 100000))
        tail = file.read().decode(errors="replace")
    settings = dict(re.findall(r"^; (\w+) = (.*)$", tail, re.M))
    for key, value in expected.items():
        scalar = value[0] if isinstance(value, list) else value
        require(settings.get(key, "").strip('"') == scalar, f"G-code mismatch: {key}")
    layers = int(re.search(r"; total layer number: (\d+)", header)[1])
    require(layers > 0 and int(re.search(r"; model_instances: (\d+)", header)[1]) == count,
            "Layer or instance count is incorrect")
    return dict(parts=count, layers=layers, grams=float(info["weight"]),
                seconds=int(info["prediction"]), time=str(datetime.timedelta(seconds=int(info["prediction"]))),
                bed=config["curr_bed_type"], textured_plate_C=config["textured_plate_temp"][0],
                warnings=warnings)


def build(args, work):
    for folder in ("tmp", "data", "home"):
        (work / folder).mkdir()
    env = dict(os.environ, HOME=str(work / "home"), TMPDIR=str(work / "tmp"),
               CFFIXED_USER_HOME=str(work / "home"))
    names = []
    for source in args.stls:
        require(source.suffix.lower() == ".stl", f"Not STL: {source}")
        name = source.name
        if (work / name).exists():
            name = f"{len(names)+1:02d}_{name}"
        require(not (work / name).exists(), f"Duplicate name: {name}")
        shutil.copyfile(source, work / name)
        names.append("./" + name)

    def run(label, *options):
        logfile = work / f"{label}.log"
        command = [CLI, "--datadir", work / "data", "--outputdir", work, "--debug", "3",
                   "--orient", "0", "--allow-rotations=0", *options]
        with logfile.open("wb") as stream:
            result = subprocess.run(command, cwd=work, env=env, stdout=stream, stderr=subprocess.STDOUT)
        log = logfile.read_text(errors="replace")
        require(result.returncode == 0 and "Invalid option" not in log,
                f"Anycubic CLI failed, see {logfile}\n{log[-1200:]}")
        return log

    expected, changes = prepare(work, args.layer, args.material)
    machine = PROFILES / "machine" / f"{MACHINE}.json"
    logs = run("build", "--load-settings", f"{machine};{work}/process.json",
               "--load-filaments", work / "filament.json", "--arrange", "1",
               "--export-3mf", "raw.3mf", *names)
    editable_project(work, changes)
    with zipfile.ZipFile(work / "project.3mf") as archive:
        check_project(archive, expected, len(names))
    # Do not supply profiles on the second pass. Only the delivered file is used.
    logs += run("slice", "--arrange", "0", "--slice", "0", "--export-3mf",
                "verified.3mf", "project.3mf")
    stats = verify(work, expected, len(names))
    stats["cli_diagnostics"] = list(dict.fromkeys(re.findall(r"\[(?:warning|error)\]\s*([^\n]+)", logs)))
    args.out.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(work / "project.3mf", args.out)
    result = dict(file=str(args.out), material=args.material, layer_mm=args.layer, cache=str(work), **stats)
    text = json.dumps(result, indent=2, ensure_ascii=False)
    (work / "summary.json").write_text(text)
    print(text)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--material", choices=["PLA Silk", "PLA Matte", "PETG", "PLA"], required=True)
    parser.add_argument("--layer", type=float, choices=[0.12, 0.16, 0.20], required=True)
    parser.add_argument("stls", type=Path, nargs="+")
    args = parser.parse_args()
    if args.out.suffix.lower() != ".3mf":
        parser.error("--out must end in .3mf")
    CACHE.mkdir(parents=True, exist_ok=True)
    work = Path(tempfile.mkdtemp(prefix="run-", dir=CACHE))
    try:
        build(args, work)
    except Exception as exc:
        raise SystemExit(f"{exc}\nSee {work}") from exc
