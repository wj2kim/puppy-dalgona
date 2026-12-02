# /// script
# requires-python = ">=3.11"
# dependencies = ["pillow", "numpy", "scipy"]
# ///
"""스프라이트 시트를 덩어리별로 잘라 낸다.

    uv run scripts/slice_art.py inspect   # 덩어리 목록과 번호 붙인 미리보기
    uv run scripts/slice_art.py export    # Resources/ 에 이름 붙여 저장
"""
import json
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

ROOT = Path(__file__).resolve().parent.parent
SOURCE = ROOT / "art" / "source"
OUT = ROOT / "Resources"
PREVIEW = ROOT / "build" / "slices"


def load(name):
    image = Image.open(SOURCE / name).convert("RGBA")
    return image, np.array(image)


def clean(rgba):
    """AI 생성 시트 가장자리에 남은 반투명 얼룩(빨간 점 등)을 지운다."""
    alpha = rgba[..., 3]
    solid = alpha > 200
    labels, count = ndimage.label(solid)
    sizes = ndimage.sum(solid, labels, range(1, count + 1))
    keep = np.isin(labels, np.flatnonzero(sizes >= 60) + 1)
    # 남긴 덩어리 주변의 안티앨리어싱 테두리는 살린다
    keep = ndimage.binary_dilation(keep, iterations=3)
    out = rgba.copy()
    out[..., 3] = np.where(keep, alpha, 0)
    return out


def components(rgba, merge):
    mask = rgba[..., 3] > 40
    # 효과선·Z·조각처럼 떨어진 부분을 한 그림으로 묶는다
    grown = ndimage.binary_dilation(mask, iterations=merge)
    labels, count = ndimage.label(grown)
    boxes = []
    for index, region in enumerate(ndimage.find_objects(labels), start=1):
        ys, xs = region
        area = int((mask[region] & (labels[region] == index)).sum())
        if area < 400:
            continue
        boxes.append((xs.start, ys.start, xs.stop, ys.stop))
    return sorted(boxes, key=lambda b: (round(b[1] / 150), b[0]))


SHEETS = {
    "snowman-sheet.png": 14,
    "dogs-sheet.png": 10,
    "tree-frisbee-sheet.png": 14,
    "dog-fetch2-sheet.png": 6,
    "dog-snowhit-sheet.png": 6,
    "dog-belly-sheet.png": 6,
    "dog-wag-sheet.png": 6,
    "dog-dive-sheet.png": 3,
    "dog-walk-sheet.png": 6,
    "dachshund-belly-sheet.png": 6,
}


def inspect():
    PREVIEW.mkdir(parents=True, exist_ok=True)
    for name, merge in SHEETS.items():
        image, rgba = load(name)
        rgba = clean(rgba)
        boxes = components(rgba, merge)
        preview = Image.new("RGBA", image.size, (60, 60, 60, 255))
        preview.alpha_composite(Image.fromarray(rgba))
        draw = ImageDraw.Draw(preview)
        print(name)
        for i, box in enumerate(boxes):
            draw.rectangle(box, outline=(0, 255, 120, 255), width=3)
            draw.text((box[0] + 4, box[1] + 4), str(i), fill=(255, 255, 0, 255))
            print(f"  {i:2d} {box} {box[2] - box[0]}x{box[3] - box[1]}")
        preview.convert("RGB").save(PREVIEW / name)


def strip_shadow(rgba):
    """바닥 회색 그림자를 지운다. 그림자는 앱에서 땅에 붙여 따로 그린다."""
    rgb = rgba[..., :3].astype(int)
    spread = rgb.max(axis=2) - rgb.min(axis=2)
    value = rgb.max(axis=2)
    rows = np.arange(rgba.shape[0])[:, None]
    bottom = rows > rgba.shape[0] * 0.75
    shadow = bottom & (spread < 42) & (value > 120) & (value < 222)
    out = rgba.copy()
    out[..., 3] = np.where(shadow, 0, out[..., 3])
    return clean(out)


def trim(rgba):
    ys, xs = np.nonzero(rgba[..., 3] > 10)
    return rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]


def muzzle(rgba):
    """오른쪽을 보는 강아지의 코끝(위쪽 70% 안에서 가장 오른쪽 픽셀)"""
    alpha = rgba[..., 3] > 128
    upper = alpha[: int(alpha.shape[0] * 0.7)]
    columns = np.flatnonzero(upper.any(axis=0))
    x = columns.max()
    y = int(np.flatnonzero(upper[:, x]).mean())
    return x, y


# 배율은 앱 표시 크기의 2배(레티나) 기준
DOG_ROWS = {"golden": (10, 280), "dachshund": (283, 495), "shiba": (497, 718)}
DOG_COLUMNS = {
    "sit": (1165, 1385), "happy": (1385, 1620), "sleep": (1620, 1840), "sniff": (1840, 2110),
}
PORTRAIT = {"golden": (90, 10, 380, 280), "dachshund": (95, 283, 380, 490), "shiba": (95, 490, 380, 718)}


# 물어 오기 시트: 알아챔 → 달리기 2컷 → 점프해서 물기 → 물고 달리기 → 프리스비 옆에서 뿌듯
FETCH = {
    "golden": {
        "notice": (115, 0, 430, 265), "dash1": (470, 55, 725, 265), "dash2": (810, 60, 1065, 265),
        "leap": (1130, 0, 1420, 265), "carry": (1465, 55, 1765, 265), "proud": (1800, 55, 2095, 265),
    },
    "dachshund": {
        "notice": (110, 268, 400, 500), "dash1": (468, 320, 715, 500), "dash2": (800, 320, 1042, 500),
        "leap": (1105, 280, 1400, 500), "carry": (1466, 318, 1740, 500), "proud": (1785, 320, 2092, 500),
    },
    "shiba": {
        "notice": (125, 505, 392, 724), "dash1": (470, 545, 695, 724), "dash2": (783, 540, 1017, 724),
        "leap": (1108, 490, 1400, 724), "carry": (1466, 538, 1738, 724), "proud": (1772, 538, 2092, 724),
    },
}


def disc(rgba):
    """그림 속 빨간 프리스비의 가운데"""
    rgb = rgba[..., :3].astype(int)
    red = (rgba[..., 3] > 128) & (rgb[..., 0] > 200) & (rgb[..., 1] < 150) & (rgb[..., 2] < 140) & (rgb[..., 0] - rgb[..., 1] > 90)
    ys, xs = np.nonzero(red)
    return xs.mean(), ys.mean()


# 눈 맞기 시트: 가만히 → 놀람(눈덩이 날아옴) → 머리에 퍽 → 털기 → 눈 얹고 헤헤
SNOWHIT_ROWS = {"golden": (5, 266), "dachshund": (268, 474), "shiba": (476, 716)}
SNOWHIT_COLUMNS = {
    "rest": (255, 545), "snowsurprise": (585, 948), "snowhit": (945, 1272),
    "snowshake": (1280, 1600), "snowhappy": (1615, 1915),
}


# 발라당 시트: 알아챔 → 발라당 → 헤헤(혀) → 꼼지락 → 하트.
# 닥스훈트는 꼬리가 엉덩이 쪽에 붙은 따로 받은 시트를 쓴다.
DACHSHUND_BELLY_ROWS = (380, 640)
DACHSHUND_BELLY_COLUMNS = {"pet0": (20, 350), "pet1": (350, 682), "pet2": (682, 985), "pet3": (985, 1335), "pet4": (1335, 1650)}
BELLY_ROWS = {"golden": (0, 246), "dachshund": (250, 482), "shiba": (484, 716)}
BELLY_COLUMNS = {"pet0": (170, 490), "pet1": (540, 880), "pet2": (905, 1245), "pet3": (1280, 1635), "pet4": (1655, 1985)}


# 걷기 시트: 대각선 다리끼리 번갈아 내딛는 4컷
WALK_ROWS = {"golden": (80, 345), "dachshund": (435, 650), "shiba": (720, 995)}
WALK_COLUMNS = {"walk1": (20, 375), "walk2": (375, 730), "walk3": (730, 1085), "walk4": (1085, 1440)}


# 꼬리 흔들기 시트: 꼬리 왼쪽(미소) ↔ 꼬리 오른쪽(웃음) 두 컷을 번갈아 보여 준다
WAG_ROWS = {"golden": (0, 366), "dachshund": (370, 700), "shiba": (705, 1076)}
WAG_COLUMNS = {"wag1": (255, 705), "wag2": (755, 1185)}


# 눈 파고들기 시트: 쳐다봄 → 웅크림 → 뛰어듦 → 머리 박음 → 파묻힘 → 꿈틀 → 빼꼼 → 고개 → 일어남 → 눈 얹고 짠.
# 컷마다 눈 더미가 같이 그려져 있고 몸이 안 보이는 컷도 있어서, 크기·색은 첫 컷 하나로 정해 전부에 똑같이 쓴다.
DIVE_ROWS = {"golden": (100, 292), "dachshund": (370, 550), "shiba": (600, 815)}
DIVE_COLUMNS = [
    (10, 216), (216, 392), (392, 565), (565, 733), (735, 894),
    (896, 1058), (1058, 1225), (1225, 1393), (1393, 1566), (1566, 1765),
]


def fur(rgba):
    """외곽선·흰 눈·빨간 프리스비·노란 효과선을 뺀 털 픽셀"""
    rgb = rgba[..., :3].astype(int)
    value = rgb.max(axis=2)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    # 흰 눈은 밝기가 아니라 채도로 가른다. 골든의 밝은 크림색 털도 빨강 값이 250을 넘는다.
    # 눈 더미의 푸른 그늘(파랑이 빨강보다 큼)도 털이 아니다.
    snow = ((value > 235) & (value - rgb.min(axis=2) < 25)) | (b > r)
    return (rgba[..., 3] > 200) & (value > 110) & ~snow & ~((r - g > 90) & (g < 150)) & ~((g > 170) & (b < 90))


def fur_color(rgba, saturated=False, bright=False):
    """털 바탕색: 털 픽셀을 색 구간으로 묶어 가장 많은 구간의 평균.
    saturated: 시바처럼 주황 털과 크림색 배가 섞인 견종은 채도 높은 털만 본다.
    bright: 골든처럼 한 가지 색인 견종은 밝은 털 전체(밝기 상위 60%)의 평균을 쓴다.
    구간 하나만 보면 시트마다 다른 노란기·명암 차이를 놓친다."""
    pixels = rgba[fur(rgba)][:, :3].astype(int)
    if bright:
        lum = pixels @ np.array([0.299, 0.587, 0.114])
        return pixels[lum >= np.percentile(lum, 40)].mean(axis=0)
    if saturated:
        top_value = pixels.max(axis=1)
        pixels = pixels[(top_value - pixels.min(axis=1)) / top_value > 0.4]
    bins = pixels // 12
    keys, counts = np.unique(bins, axis=0, return_counts=True)
    top = keys[np.argmax(counts)]
    return pixels[(bins == top).all(axis=1)].mean(axis=0)


def recolor(rgba, gain, base):
    """바탕 털색과 비슷한 픽셀만 채널별로 곱해서 맞춘다(명암은 그대로 남는다).
    닥스훈트 황갈색 다리, 시바 크림색 배처럼 다른 색 부분은 건드리지 않는다."""
    out = rgba.copy()
    distance = np.linalg.norm(rgba[..., :3].astype(float) - base, axis=2)
    mask = fur(rgba) & (distance < 90)
    rgb = out[..., :3].astype(float)
    out[..., :3] = np.where(mask[..., None], np.clip(rgb * gain, 0, 255), rgb).astype(np.uint8)
    return out


def body_area(rgba):
    """몸통 면적. 그림 속 프리스비(빨강), 머리 위 눈(흰색), 효과선(노랑)은 뺀다."""
    rgb = rgba[..., :3].astype(int)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    value = rgb.max(axis=2)
    props = ((r - g > 90) & (g < 150)) | ((value > 240) & (value - rgb.min(axis=2) < 20)) | ((g > 170) & (b < 90))
    mask = ndimage.binary_dilation(rgba[..., 3] > 128, iterations=2)
    labels, count = ndimage.label(mask)
    sizes = ndimage.sum(mask, labels, range(1, count + 1))
    body = labels == int(np.argmax(sizes)) + 1
    return int((body & (rgba[..., 3] > 128) & ~props).sum())


def body_box(rgba):
    """효과선·그림 속 소품을 뺀 몸통 덩어리(가장 큰 덩어리)의 영역"""
    mask = ndimage.binary_dilation(rgba[..., 3] > 128, iterations=2)
    labels, count = ndimage.label(mask)
    sizes = ndimage.sum(mask, labels, range(1, count + 1))
    ys, xs = ndimage.find_objects(labels)[int(np.argmax(sizes))]
    return xs.start, ys.start, xs.stop, ys.stop


# 강아지는 자세와 상관없이 실루엣 면적이 같아지게 줄인다.
# 기준: 각 견종 첫 시트 앉은 컷을 DOG_SCALE로 줄였을 때의 면적.
DOG_SCALE = 0.84
# 면적만 맞추면 작아 보이는 자세. 뿌듯 컷은 꼬리를 말아 올리고 몸을 웅크려서 면적에 비해 작아 보인다.
POSE_GAIN = {"proud": 1.09}


def save(data, name, scale):
    image = Image.fromarray(data)
    size = (max(1, round(image.width * scale)), max(1, round(image.height * scale)))
    resized = image.resize(size, Image.LANCZOS)
    resized.save(OUT / f"{name}.png", optimize=True)
    print(f"{name}: {size[0]}x{size[1]} (x{scale:.2f})")
    return resized


def largest(rgba):
    """가장 큰 덩어리만 남긴다(별 옆 반짝이·흩날리는 눈송이 제거)"""
    mask = ndimage.binary_dilation(rgba[..., 3] > 128, iterations=3)
    labels, count = ndimage.label(mask)
    sizes = ndimage.sum(mask, labels, range(1, count + 1))
    out = rgba.copy()
    out[..., 3] = np.where(labels == int(np.argmax(sizes)) + 1, out[..., 3], 0)
    return out


# 트리 시트: 왼쪽 맨 트리, 오른쪽 눈 쌓인 트리. 별 위치가 같아지게 같은 크기로 자른다(오른쪽은 813px 오른쪽).
# 눈은 두 그림이 다른 곳(눈 덩어리)을 덩어리째 몇 개씩 맨 트리에 얹어서 단계별로 쌓는다.
# 반투명으로 겹치면 장식이 이중으로 비쳐 보인다.
TREE_BOX = (155, 40, 780, 862)
SNOWY_TREE_SHIFT = 813
TREE_SCALE = 0.34
TREE_SNOW_STAGES = 4
MAX_BALL_AREA = 1600  # 양말(빨간 큰 덩어리)을 뺀다


def small_round(mask, min_area, max_area):
    """덩어리 중 작고 둥근 것(전구·볼)만 남긴다. 선물 상자·리본처럼 크거나 길쭉한 건 뺀다."""
    labels, _ = ndimage.label(mask)
    keep = np.zeros_like(mask)
    for index, region in enumerate(ndimage.find_objects(labels), start=1):
        blob = labels[region] == index
        area = blob.sum()
        if min_area <= area <= max_area and area / blob.size > 0.6:
            keep[region] |= blob
    return keep


def tree_parts(plain):
    """맨 트리에서 전구·빨간 볼·별 자리를 찾는다. 두 그림은 장식 위치가 같아서 모든 단계에 그대로 쓴다.
    전구 = 거의 흰 작고 둥근 점(선물 상자의 밝은 면은 크고 네모나서 걸러진다)."""
    rgb = plain[..., :3].astype(float)
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    solid = plain[..., 3] > 200
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    # 빨간 볼은 리본(위)과 선물 상자(아래) 사이 잎 부분에만, 별은 맨 위에만 있다
    rows = np.arange(plain.shape[0])[:, None] / plain.shape[0]
    leaves = (rows > 0.33) & (rows < 0.72)
    # 지팡이 사탕과 선물 상자의 흰 부분은 전구보다 덜 노랗거나(파랑이 많다) 아래쪽에 있다
    cores = small_round(ndimage.binary_opening(solid & (lum > 235), iterations=2), 30, 2500) & (rows < 0.75)
    labels, count = ndimage.label(cores)
    blue = ndimage.mean(b, labels, range(1, count + 1))
    cores = np.isin(labels, np.flatnonzero(blue < 220) + 1)
    # 전구를 번갈아 두 묶음으로 나눠 반짝이게 한다. 둘레의 노란 번짐도 전구와 함께 바뀐다.
    labels, count = ndimage.label(cores)
    halo = (lum > 170) & (r > g)
    groups = [ndimage.binary_dilation(np.isin(labels, np.arange(1 + k, count + 1, 2)), iterations=7) & halo for k in (0, 1)]
    balls = small_round(ndimage.binary_opening(solid & (r > 170) & (g < 100) & (b < 100), iterations=3), 800, MAX_BALL_AREA) & leaves
    balls = ndimage.binary_dilation(balls, iterations=2) & (r > 150) & (r - g > 60)
    star = largest_mask(solid & (rows < 0.2) & (r > 220) & (g > 160) & (b < 150))
    return groups, balls, star


def largest_mask(mask):
    labels, count = ndimage.label(mask)
    sizes = ndimage.sum(mask, labels, range(1, count + 1))
    return labels == int(np.argmax(sizes)) + 1


def glow(rgba, mask, color, strength, radius):
    """mask 둘레에 빛 번짐을 그린다. 그림 안쪽은 빛 색으로 밝히고, 바깥 투명한 곳에는 후광을 깐다."""
    soft = ndimage.gaussian_filter(mask.astype(float), radius)
    soft = np.clip(soft / soft.max() * 2, 0, 1) * strength
    alpha = rgba[..., 3] / 255
    rgb = rgba[..., :3].astype(float)
    rgb += (np.array(color) - rgb) * (soft * 0.45 * alpha)[..., None]
    halo = soft * 0.7 * (1 - alpha)
    total = alpha + halo
    rgb = (rgb * alpha[..., None] + np.array(color) * halo[..., None]) / np.maximum(total, 1e-6)[..., None]
    out = np.empty_like(rgba)
    out[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    out[..., 3] = np.clip(total * 255, 0, 255).astype(np.uint8)
    return out


STAR_LIGHT = (255, 238, 110)
BULB_LIGHT = (255, 205, 90)


def tree_lights(rgba, covered, parts, levels, lit):
    """전구 묶음의 밝기를 바꾸고, 켜져 있으면 별·빨간 볼을 밝힌다. 눈이 덮은 자리는 건드리지 않는다.
    별과 볼 둘레로 번지는 빛은 앱(TreeLights.swift)이 움직이며 그린다."""
    groups, balls, star = parts
    rgb = rgba[..., :3].astype(float)
    for group, level in zip(groups, levels):
        rgb = np.where((group & ~covered)[..., None], rgb * [level, level * 0.92, level * 0.75], rgb)
    # 볼은 빨강만 올리고 초록·파랑은 내려서, 밝아져도 분홍빛이 아니라 진한 빨강으로 빛난다
    ball_gain = [1.35, 0.75, 0.7] if lit else 0.8
    rgb = np.where((balls & ~covered)[..., None], rgb * ball_gain, rgb)
    out = rgba.copy()
    out[..., :3] = np.clip(rgb, 0, 255).astype(np.uint8)
    if lit:
        # 별은 안쪽만 밝힌다. 번짐까지 구우면 갈색 테두리가 바래서 별 모양이 흐려진다
        out[..., :3] = np.where(star[..., None], (out[..., :3] * 0.45 + np.array(STAR_LIGHT) * 0.55).astype(np.uint8), out[..., :3])
        for group, level in zip(groups, levels):
            if level == 1:
                out = glow(out, group & ~covered, BULB_LIGHT, 0.9, 9)
    return out


def light_points(parts, shape):
    """별과 빨간 볼의 가운데(포인트, 트리 밑변 가운데 기준)"""
    _, balls, star = parts
    labels, count = ndimage.label(ndimage.binary_opening(balls, iterations=3))
    centers = {"star": ndimage.center_of_mass(star)}
    for index, center in enumerate(ndimage.center_of_mass(balls, labels, range(1, count + 1))):
        centers[f"ball{index}"] = center
    half = TREE_SCALE / 2
    return {name: [round((x - shape[1] / 2) * half, 1), round((shape[0] - y) * half, 1)] for name, (y, x) in centers.items()}


def export_trees():
    rgba = clean(load("tree-sheet.png")[1])
    left, top, right, bottom = TREE_BOX
    plain = largest(strip_shadow(rgba[top:bottom, left:right]))
    snowy = largest(rgba[top:bottom, left + SNOWY_TREE_SHIFT:right + SNOWY_TREE_SHIFT])
    ys, xs = np.nonzero((plain[..., 3] > 10) | (snowy[..., 3] > 10))
    box = np.s_[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    # 별 후광이 잘리지 않게 위와 양옆에 여백을 둔다(아래는 바닥에 붙어야 해서 두지 않는다)
    pad = ((40, 0), (40, 40), (0, 0))
    plain, snowy = np.pad(plain[box], pad), np.pad(snowy[box], pad)

    # 눈 덩어리 = 오른쪽 그림의 흰 부분. 덩어리마다 테두리선까지 넉넉히 감싸서 통째로 얹는다.
    rgb = snowy[..., :3].astype(int)
    white = (snowy[..., 3] > 200) & (rgb.min(axis=2) > 215)
    labels, count = ndimage.label(ndimage.binary_opening(white, iterations=2))
    order = np.random.default_rng(7).permutation(count) % TREE_SNOW_STAGES
    stage_of = np.full(labels.shape, TREE_SNOW_STAGES)
    for index in range(count):
        blob = ndimage.binary_dilation(labels == index + 1, iterations=8)
        stage_of[blob] = np.minimum(stage_of[blob], order[index])
    print(f"tree snow blobs: {count}")
    parts = tree_parts(plain)
    snow = ndimage.binary_dilation(white, iterations=2)
    (OUT / "lights.json").write_text(json.dumps(light_points(parts, plain.shape), indent=1))
    # 꺼짐은 전구를 모두 어둡게, 켜짐은 두 묶음이 번갈아 밝아진다
    variants = {
        "off": ((0.5, 0.5), False),
        "on1": ((1, 0.55), True),
        "on2": ((0.55, 1), True),
    }
    for stage in range(TREE_SNOW_STAGES + 1):
        pasted = stage_of < stage
        data = np.where(pasted[..., None], snowy, plain)
        for variant, settings in variants.items():
            save(tree_lights(data, pasted & snow, parts, *settings), f"tree{stage}-{variant}", TREE_SCALE)


def export():
    OUT.mkdir(parents=True, exist_ok=True)
    jobs = []
    for breed, (top, bottom) in DOG_ROWS.items():
        for pose, (left, right) in DOG_COLUMNS.items():
            jobs.append(("dogs-sheet.png", breed, f"{breed}-{pose}", (left, top, right, bottom), DOG_SCALE, True))
        jobs.append(("dogs-sheet.png", None, f"{breed}-portrait", PORTRAIT[breed], 0.5, True))
    for breed in DOG_ROWS:
        for pose, box in FETCH[breed].items():
            jobs.append(("dog-fetch2-sheet.png", breed, f"{breed}-{pose}", box, DOG_SCALE, True))
        for pose, (left, right) in WAG_COLUMNS.items():
            top, bottom = WAG_ROWS[breed]
            jobs.append(("dog-wag-sheet.png", breed, f"{breed}-{pose}", (left, top, right, bottom), DOG_SCALE, True))
        for pose, (left, right) in WALK_COLUMNS.items():
            top, bottom = WALK_ROWS[breed]
            jobs.append(("dog-walk-sheet.png", breed, f"{breed}-{pose}", (left, top, right, bottom), DOG_SCALE, False))
        if breed == "dachshund":
            sheet, rows, columns = "dachshund-belly-sheet.png", DACHSHUND_BELLY_ROWS, DACHSHUND_BELLY_COLUMNS
        else:
            sheet, rows, columns = "dog-belly-sheet.png", BELLY_ROWS[breed], BELLY_COLUMNS
        for pose, (left, right) in columns.items():
            jobs.append((sheet, breed, f"{breed}-{pose}", (left, rows[0], right, rows[1]), DOG_SCALE, True))
        for pose, (left, right) in SNOWHIT_COLUMNS.items():
            top, bottom = SNOWHIT_ROWS[breed]
            jobs.append(("dog-snowhit-sheet.png", breed, f"{breed}-{pose}", (left, top, right, bottom), DOG_SCALE, True))
        top, bottom = DIVE_ROWS[breed]
        for i, (left, right) in enumerate(DIVE_COLUMNS):
            # 눈 더미의 회색 그늘이 그림자로 지워지지 않게 그림자 지우기는 하지 않는다
            jobs.append(("dog-dive-sheet.png", breed, f"{breed}-dive{i}", (left, top, right, bottom), DOG_SCALE, False))
    for stage, (left, right) in enumerate([(395, 702), (1030, 1275), (1285, 1565), (1570, 1850), (1855, 2165)]):
        jobs.append(("snowman-sheet.png", None, f"snowman{stage}", (left, 45, right, 505), 0.5, True))
    for name, box in {
        "ball": (500, 550, 620, 670), "splat1": (1025, 525, 1230, 685),
        "splat2": (1320, 525, 1530, 680), "splat3": (1645, 545, 1815, 660),
    }.items():
        jobs.append(("snowman-sheet.png", None, name, box, 0.3, False))
    for name, box in {
        "frisbee-flying": (1150, 155, 1550, 440), "frisbee-ground": (930, 540, 1300, 775),
        "frisbee-side": (1315, 585, 1615, 715),
    }.items():
        jobs.append(("tree-frisbee-sheet.png", None, name, box, 0.2, False))

    sheets = {}
    crops = {}
    for sheet, _, name, box, _, has_shadow in jobs:
        if sheet not in sheets:
            sheets[sheet] = clean(load(sheet)[1])
        left, top, right, bottom = box
        crop = sheets[sheet][top:bottom, left:right]
        crops[name] = trim(strip_shadow(crop) if has_shadow else clean(crop))

    # 컷마다 털 바탕색을 재서, 견종에서 가장 밝은 바탕색에 맞춘다.
    # 평균·중앙값은 두꺼운 외곽선 주변의 중간 밝기 픽셀에 끌려가서, 가장 흔한 색(최빈값)을 쓴다.
    def is_dive(name):
        return "-dive" in name

    base = {
        name: fur_color(crops[name], saturated=breed == "shiba", bright=breed == "golden")
        for _, breed, name, *_ in jobs if breed is not None and (not is_dive(name) or name.endswith("-dive0"))
    }
    for breed in DOG_ROWS:
        names = [n for n in base if n.startswith(f"{breed}-") and not n.endswith("-portrait")]
        target = max((base[n] for n in names), key=lambda c: c.sum())
        print(f"{breed}: #{''.join(f'{int(v):02X}' for v in target)}")
        for name in names:
            crops[name] = recolor(crops[name], target / base[name], base[name])
        first = base[f"{breed}-dive0"]
        for name in [n for n in crops if n.startswith(f"{breed}-dive") and n != f"{breed}-dive0"]:
            crops[name] = recolor(crops[name], target / first, first)

    mouths, discs, anchors = {}, {}, {}
    for sheet, breed, name, _, scale, _ in jobs:
        if breed is not None and is_dive(name):
            # 눈 더미가 면적에 섞이지 않게 털 픽셀 수로 견준다
            scale = DOG_SCALE * (fur(crops[f"{breed}-sit"]).sum() / fur(crops[f"{breed}-dive0"]).sum()) ** 0.5
        elif breed is not None:
            scale = DOG_SCALE * (body_area(crops[f"{breed}-sit"]) / body_area(crops[name])) ** 0.5
            scale *= POSE_GAIN.get(name.split("-", 1)[1], 1)
        resized = save(crops[name], name, scale)
        if breed is None:
            continue
        # 기준점은 몸통 가운데 발끝. 컷이 바뀌어도 몸이 같은 자리에 선다.
        pixels = np.array(resized)
        size = resized.size
        x0, _, x1, y1 = body_box(pixels)
        if is_dive(name):
            # 기준점은 눈 더미 밑변 가운데. 강아지가 파고들어도 더미는 제자리에 있다.
            xs = np.flatnonzero((pixels[y1 - max(2, (y1 // 10)):y1, :, 3] > 128).any(axis=0))
            x0, x1 = xs.min(), xs.max()
        ax, ay = (x0 + x1) / 2, y1
        anchors[name] = [round(ax / size[0], 4), round((size[1] - ay) / size[1], 4)]

        def to_points(x, y):
            return [round((x - ax) / 2, 1), round((ay - y) / 2, 1)]

        if name.endswith("-proud"):
            discs[name] = to_points(*disc(pixels))
        if sheet == "dogs-sheet.png" or name.endswith(("-dash1", "-dash2")):
            mouths[name] = to_points(*muzzle(pixels))
    export_trees()
    export_icons()
    for file, table in [("mouths", mouths), ("discs", discs), ("anchors", anchors)]:
        (OUT / f"{file}.json").write_text(json.dumps(table, indent=1))


def darkness(rgba):
    """흰 바탕 위 검은 그림을 검은색 + 투명도로 바꾼다. 안티앨리어싱 테두리는 반투명으로 남는다."""
    lum = rgba[..., :3].astype(float) @ np.array([0.299, 0.587, 0.114])
    return (rgba[..., 3] / 255) * (1 - lum / 255)


def square(image, pad):
    """내용 영역을 잘라 가운데 정사각형으로 놓는다"""
    image = image.crop(image.getbbox())
    side = round(max(image.size) * (1 + pad * 2))
    canvas = Image.new("RGBA", (side, side))
    canvas.paste(image, ((side - image.width) // 2, (side - image.height) // 2))
    return canvas


def export_icons():
    # 메뉴바 아이콘은 템플릿 이미지라 검은 부분의 투명도만 쓴다. 밝은·어두운 메뉴바에 맞춰 macOS가 색을 입힌다.
    rgba = np.array(Image.open(SOURCE / "menubar-icon.png").convert("RGBA"))
    mark = np.zeros_like(rgba)
    mark[..., 3] = (darkness(rgba) * 255).astype(np.uint8)
    # 정사각형에 여백을 두면 가로로 넓은 그림이 작아진다. 내용만 잘라 낸다. 표시 크기는 앱이 메뉴바 높이에 맞춰 정하므로 넉넉히(높이 64px) 저장한다.
    image = Image.fromarray(mark)
    image = image.crop(image.getbbox())
    image.resize((round(image.width * 64 / image.height), 64), Image.LANCZOS).save(OUT / "menubar.png", optimize=True)

    # 앱 아이콘: 둥근 사각형 바깥의 흰 바탕을 투명하게 하고, macOS 아이콘 격자(1024 안의 824)에 맞춘다
    rgba = np.array(Image.open(SOURCE / "app-icon.png").convert("RGBA"))
    light = darkness(rgba) < 0.5
    labels, _ = ndimage.label(light)
    edge = np.unique(np.concatenate([labels[0], labels[-1], labels[:, 0], labels[:, -1]]))
    outside = np.isin(labels, edge[edge > 0])
    rim = ndimage.binary_dilation(outside, iterations=2) & ~outside
    alpha = np.where(outside, 0, 255).astype(float)
    alpha[rim] = darkness(rgba)[rim] * 255
    rgba[..., 3] = alpha.astype(np.uint8)
    rgba[rim, :3] = 0
    tile = square(Image.fromarray(rgba), 0).resize((824, 824), Image.LANCZOS)
    icon = Image.new("RGBA", (1024, 1024))
    icon.paste(tile, (100, 100))
    with tempfile.TemporaryDirectory() as tmp:
        iconset = Path(tmp) / "AppIcon.iconset"
        iconset.mkdir()
        for size in (16, 32, 128, 256, 512):
            icon.resize((size, size), Image.LANCZOS).save(iconset / f"icon_{size}x{size}.png")
            icon.resize((size * 2, size * 2), Image.LANCZOS).save(iconset / f"icon_{size}x{size}@2x.png")
        subprocess.run(["iconutil", "-c", "icns", str(iconset), "-o", str(OUT / "AppIcon.icns")], check=True)
    PREVIEW.mkdir(parents=True, exist_ok=True)
    icon.save(PREVIEW / "app-icon.png")
    print("icons: menubar.png, AppIcon.icns")


def contact():
    files = sorted(OUT.glob("*.png"))
    cell = 260
    sheet = Image.new("RGBA", (cell * 8, cell * ((len(files) + 7) // 8)), (90, 90, 90, 255))
    draw = ImageDraw.Draw(sheet)
    for i, path in enumerate(files):
        image = Image.open(path)
        x, y = (i % 8) * cell, (i // 8) * cell
        sheet.alpha_composite(image, (x + (cell - image.width) // 2, y + cell - 30 - image.height))
        draw.text((x + 4, y + cell - 20), path.stem, fill=(255, 255, 0, 255))
    PREVIEW.mkdir(parents=True, exist_ok=True)
    sheet.convert("RGB").save(PREVIEW / "contact.png")


if __name__ == "__main__":
    {"inspect": inspect, "export": export, "contact": contact}[sys.argv[1]]()
