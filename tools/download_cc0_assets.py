#!/usr/bin/env python3
"""下载 CC0 素材：Poly Haven PBR 材质/道具（API），清单写入 assets/cc0/ASSETS.md。
角色模型（Quaternius CC0）需从 itch.io 手动下载，见 ASSETS.md 说明。
"""
import json
import os
import urllib.request

ROOT = os.path.join(os.path.dirname(__file__), "..")
OUT = os.path.join(ROOT, "assets", "cc0")
UA = {"User-Agent": "NeonDistrict/1.0 (Godot alley scene)"}

TEXTURES = ["asphalt_02", "brick_wall_02", "concrete_wall_004",
            "concrete_pavement_02", "rusty_metal_shutter", "metal_plate",
            "corrugated_iron", "blue_plaster_weathered"]
MODELS = ["exterior_aircon_unit", "street_lamp_01", "trashbag",
          "plastic_crate_01", "power_box_01", "utility_box_01",
          "modular_pipes", "metal_trash_can", "cardboard_box_01"]


def get_json(url):
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)


def download(url, dest):
    if os.path.exists(dest) and os.path.getsize(dest) > 0:
        return
    os.makedirs(os.path.dirname(dest), exist_ok=True)
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=60) as r, open(dest, "wb") as f:
        while True:
            chunk = r.read(1 << 16)
            if not chunk:
                break
            f.write(chunk)
    print("downloaded", dest, os.path.getsize(dest))


def main():
    lines = ["# CC0 素材清单", "",
             "全部素材为 CC0 1.0（公共领域），可商用、无需署名，此处记录来源以备查。", ""]
    for slug in TEXTURES:
        files = get_json(f"https://api.polyhaven.com/files/{slug}")
        for map_name in ["Diffuse", "nor_gl", "Rough", "arm"]:
            try:
                entry = files[map_name]["1k"]["jpg"]
            except KeyError:
                continue
            download(entry["url"], os.path.join(OUT, "textures", slug, os.path.basename(entry["url"])))
        lines.append(f"- 材质 `{slug}`：Poly Haven https://polyhaven.com/a/{slug} （CC0，1k PBR）")
    for slug in MODELS:
        files = get_json(f"https://api.polyhaven.com/files/{slug}")
        try:
            entry = files["gltf"]["1k"]["gltf"]
        except KeyError:
            print("no gltf 1k for", slug, list(files.keys()))
            continue
        dest_dir = os.path.join(OUT, "models", slug)
        download(entry["url"], os.path.join(dest_dir, os.path.basename(entry["url"])))
        for rel_path, inc in entry.get("include", {}).items():
            download(inc["url"], os.path.join(dest_dir, rel_path))
        lines.append(f"- 道具 `{slug}`：Poly Haven https://polyhaven.com/a/{slug} （CC0，glTF 1k）")
    lines += ["",
              "- 角色 `Male.glb`：Quaternius Universal Base Characters https://quaternius.itch.io/universal-base-characters （CC0）",
              "- 动画 `UAL1_Standard.glb`：Quaternius Universal Animation Library https://quaternius.itch.io/universal-animation-library （CC0，Idle/Walk/Jog/Sprint）",
              "- 角色服装为本项目程序化生成的布料 PBR 材质与骨骼挂载网格（原创）。",
              "- 招牌字形、霓虹灯管、电缆走向为本项目原创程序化生成。"]
    os.makedirs(OUT, exist_ok=True)
    with open(os.path.join(OUT, "ASSETS.md"), "w") as f:
        f.write("\n".join(lines) + "\n")
    print("done")


if __name__ == "__main__":
    main()
