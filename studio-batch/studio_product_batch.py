from __future__ import annotations

import io
import math
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageEnhance, ImageFilter, ImageOps
from rembg import new_session, remove


INPUT_DIR = Path("input")
OUTPUT_DIR = Path("outputs")

def load_rgb(path: Path) -> Image.Image:
    image = Image.open(path)
    image = ImageOps.exif_transpose(image)
    return image.convert("RGB")


def studio_background(size: tuple[int, int]) -> Image.Image:
    w, h = size
    y = np.linspace(0, 1, h, dtype=np.float32)[:, None]
    x = np.linspace(0, 1, w, dtype=np.float32)[None, :]
    radial = ((x - 0.42) ** 2 + (y - 0.26) ** 2) ** 0.5
    radial = np.clip(1 - radial * 1.55, 0, 1)
    vertical = 1 - y * 0.11
    base = np.array([236, 237, 235], dtype=np.float32)
    light = np.array([252, 252, 250], dtype=np.float32)
    bg = base * (1 - radial[..., None]) + light * radial[..., None]
    bg *= vertical[..., None]
    bg = np.clip(bg, 0, 255).astype(np.uint8)
    return Image.fromarray(bg, "RGB")


def alpha_bbox(rgba: Image.Image) -> tuple[int, int, int, int] | None:
    alpha = rgba.getchannel("A")
    mask = alpha.point(lambda p: 255 if p > 18 else 0)
    bbox = mask.getbbox()
    if bbox is None:
        return None
    return bbox


def trim_and_scale(rgba: Image.Image, canvas_size: tuple[int, int]) -> Image.Image:
    bbox = alpha_bbox(rgba)
    if bbox is None:
        return rgba

    w, h = canvas_size
    bw = bbox[2] - bbox[0]
    bh = bbox[3] - bbox[1]
    pad_x = max(18, int(bw * 0.045))
    pad_y = max(18, int(bh * 0.045))
    bbox = (
        max(0, bbox[0] - pad_x),
        max(0, bbox[1] - pad_y),
        min(rgba.width, bbox[2] + pad_x),
        min(rgba.height, bbox[3] + pad_y),
    )
    subject = rgba.crop(bbox)

    max_w = int(w * 0.82)
    max_h = int(h * 0.78)
    scale = min(max_w / subject.width, max_h / subject.height, 1.35)
    new_size = (max(1, int(subject.width * scale)), max(1, int(subject.height * scale)))
    subject = subject.resize(new_size, Image.Resampling.LANCZOS)

    # Improve product clarity after extraction, while keeping labels natural.
    rgb = subject.convert("RGB")
    rgb = ImageOps.autocontrast(rgb, cutoff=0.5)
    rgb = ImageEnhance.Color(rgb).enhance(0.96)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.06)
    rgb = ImageEnhance.Sharpness(rgb).enhance(1.18)
    subject = Image.merge("RGBA", (*rgb.split(), subject.getchannel("A")))

    canvas = Image.new("RGBA", canvas_size, (0, 0, 0, 0))
    x = (w - subject.width) // 2
    y = int((h - subject.height) * 0.48)
    canvas.alpha_composite(subject, (x, y))
    return canvas


def make_shadow(subject_layer: Image.Image, strength: int = 80) -> Image.Image:
    alpha = subject_layer.getchannel("A")
    bbox = alpha.getbbox()
    shadow = Image.new("RGBA", subject_layer.size, (0, 0, 0, 0))
    if bbox is None:
        return shadow

    w, h = subject_layer.size
    sx = max(1, int((bbox[2] - bbox[0]) * 0.04))
    sy = max(1, int((bbox[3] - bbox[1]) * 0.09))
    mask = alpha.filter(ImageFilter.GaussianBlur(radius=max(18, int(min(w, h) * 0.018))))
    mask = ImageChops.offset(mask, sx, sy)
    mask = mask.point(lambda p: int(p * strength / 255))
    shadow = Image.new("RGBA", subject_layer.size, (20, 20, 18, 0))
    shadow.putalpha(mask)
    return shadow


def polish_final(image: Image.Image) -> Image.Image:
    image = image.convert("RGB")
    image = ImageEnhance.Brightness(image).enhance(1.025)
    image = ImageEnhance.Contrast(image).enhance(1.035)
    image = ImageEnhance.Sharpness(image).enhance(1.08)
    return image


def mask_to_subject(original: Image.Image, mask: np.ndarray) -> Image.Image:
    mask = (mask > 0).astype(np.uint8) * 255
    mask = cv2.medianBlur(mask, 3)
    mask = cv2.GaussianBlur(mask, (0, 0), 0.85)
    return Image.merge("RGBA", (*original.convert("RGB").split(), Image.fromarray(mask, "L")))


def fill_mask_holes(mask: np.ndarray) -> np.ndarray:
    h, w = mask.shape
    flood = mask.copy().astype(np.uint8)
    flood = cv2.copyMakeBorder(flood, 1, 1, 1, 1, cv2.BORDER_CONSTANT, value=0)
    cv2.floodFill(flood, None, (0, 0), 255)
    flood = flood[1 : h + 1, 1 : w + 1]
    holes = cv2.bitwise_not(flood)
    return cv2.bitwise_or(mask, holes)


def material_mask_slider(original: Image.Image, roi: tuple[int, int, int, int]) -> Image.Image:
    rgb = np.array(original.convert("RGB"))
    hsv = cv2.cvtColor(rgb, cv2.COLOR_RGB2HSV)
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    sat = hsv[:, :, 1]
    val = hsv[:, :, 2]

    dark = ((gray < 125) & (sat < 92)).astype(np.uint8) * 255
    dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8), iterations=1)

    red_raw = (((hsv[:, :, 0] < 9) | (hsv[:, :, 0] > 172)) & (sat > 82) & (val > 55)).astype(np.uint8) * 255
    near_product = cv2.dilate(dark, np.ones((31, 31), np.uint8), iterations=1)
    red = cv2.bitwise_and(red_raw, near_product)

    mask = cv2.bitwise_or(dark, red)
    roi_mask = np.zeros_like(mask)
    x1, y1, x2, y2 = roi
    roi_mask[y1:y2, x1:x2] = 255
    mask = cv2.bitwise_and(mask, roi_mask)
    count, labels, stats, _ = cv2.connectedComponentsWithStats(mask, 8)
    filtered = np.zeros_like(mask)
    for label in range(1, count):
        area = stats[label, cv2.CC_STAT_AREA]
        if area >= 18:
            filtered[labels == label] = 255
    mask = filtered
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((4, 4), np.uint8), iterations=1)
    mask = cv2.dilate(mask, np.ones((3, 3), np.uint8), iterations=1)
    return mask_to_subject(original, mask)


def dark_object_mask(original: Image.Image, roi: tuple[int, int, int, int] | None = None) -> Image.Image:
    rgb = np.array(original.convert("RGB"))
    gray = cv2.cvtColor(rgb, cv2.COLOR_RGB2GRAY)
    mask = (gray < 138).astype(np.uint8) * 255
    if roi is not None:
        roi_mask = np.zeros_like(mask)
        x1, y1, x2, y2 = roi
        roi_mask[y1:y2, x1:x2] = 255
        mask = cv2.bitwise_and(mask, roi_mask)
    mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((11, 11), np.uint8), iterations=2)
    mask = fill_mask_holes(mask)
    mask = cv2.dilate(mask, np.ones((5, 5), np.uint8), iterations=1)
    return mask_to_subject(original, mask)


def compose_subject(subject_rgba: Image.Image, source_size: tuple[int, int], output_path: Path) -> None:
    subject_layer = trim_and_scale(subject_rgba, source_size)
    background = studio_background(source_size).convert("RGBA")
    shadow = make_shadow(subject_layer)
    composed = Image.alpha_composite(background, shadow)
    composed = Image.alpha_composite(composed, subject_layer)
    polish_final(composed).save(output_path, quality=94, subsampling=1, optimize=True)


def remove_background(image: Image.Image, session) -> Image.Image:
    with io.BytesIO() as src:
        image.save(src, format="PNG")
        result = remove(
            src.getvalue(),
            session=session,
            alpha_matting=True,
            alpha_matting_foreground_threshold=240,
            alpha_matting_background_threshold=12,
            alpha_matting_erode_size=8,
            post_process_mask=True,
        )
    return Image.open(io.BytesIO(result)).convert("RGBA")


def process_one(path: Path, session) -> Path:
    original = load_rgb(path)
    rgba = remove_background(original, session)
    subject_layer = trim_and_scale(rgba, original.size)
    background = studio_background(original.size).convert("RGBA")
    shadow = make_shadow(subject_layer)
    composed = Image.alpha_composite(background, shadow)
    composed = Image.alpha_composite(composed, subject_layer)
    final = polish_final(composed)

    out = OUTPUT_DIR / f"{path.stem}_studio.jpg"
    final.save(out, quality=94, subsampling=1, optimize=True)
    return out


def make_contact_sheet(paths: list[Path]) -> None:
    thumbs = []
    label_h = 34
    cell_w, cell_h = 220, 292
    for path in paths:
        im = Image.open(path).convert("RGB")
        im.thumbnail((cell_w, cell_h - label_h), Image.Resampling.LANCZOS)
        cell = Image.new("RGB", (cell_w, cell_h), (244, 244, 242))
        x = (cell_w - im.width) // 2
        y = (cell_h - label_h - im.height) // 2
        cell.paste(im, (x, y))
        draw = ImageDraw.Draw(cell)
        draw.text((8, cell_h - label_h + 8), path.name.replace("_studio.jpg", ""), fill=(44, 44, 42))
        thumbs.append(cell)

    cols = 4
    rows = math.ceil(len(thumbs) / cols)
    sheet = Image.new("RGB", (cols * cell_w, rows * cell_h), (230, 230, 226))
    for i, thumb in enumerate(thumbs):
        sheet.paste(thumb, ((i % cols) * cell_w, (i // cols) * cell_h))
    sheet.save(OUTPUT_DIR / "_contact_sheet_studio.jpg", quality=92, optimize=True)


def main() -> None:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    paths = sorted(INPUT_DIR.glob("*.jpg"))
    session = new_session("u2net")
    outputs = []
    for i, path in enumerate(paths, 1):
        out = process_one(path, session)
        outputs.append(out)
        print(f"{i:02d}/{len(paths)} {path.name} -> {out.name}", flush=True)
    make_contact_sheet(outputs)


if __name__ == "__main__":
    main()
