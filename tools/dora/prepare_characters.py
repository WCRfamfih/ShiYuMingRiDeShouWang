"""Prepare the native-free character scenes in a staging copy of the Godot project."""
from pathlib import Path
import sys

FRAME_SCRIPT = "res://scripts/stage/dora_frame_rig.gd"


def prepare(stage: Path):
    runtime = stage / "assets/character/story/runtime"
    scenes = [runtime / f"{name}.tscn" for name in ("lin", "npc", "shen")]
    scenes.append(stage / "scenes/player.tscn")
    for path in scenes:
        data = path.read_text(encoding="utf-8-sig")
        if "RigbySkeleton2D" not in data:
            continue
        # Native scenes carry the original 4K sheets as export hints. The frame
        # player reads baked sheets instead; avoid loading both generations into VRAM.
        lines = [
            line for line in data.splitlines()
            if not (
                line.startswith("[ext_resource") and line.endswith(('id="atlas_page"]', 'id="material_atlas_page"]'))
                or line.startswith(("metadata/atlas_page =", "metadata/material_atlas_page ="))
            )
        ]
        # Every original skeleton becomes an ordinary Node2D with the frame player.
        for i, line in enumerate(lines):
            if 'type="RigbySkeleton2D"' in line:
                lines[i:i+1] = [line.replace("RigbySkeleton2D", "Node2D"), 'script = ExtResource("frame_rig")']
        lines.insert(2, f'[ext_resource type="Script" path="{FRAME_SCRIPT}" id="frame_rig"]')
        path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    for name in ("scripts/player.gd", "scripts/stage/rigby_character.gd"):
        path = stage / name
        data = path.read_text(encoding="utf-8-sig")
        if "RigbySkeleton2D" not in data:
            continue
        header, tail = data.replace("RigbySkeleton2D", "FrameRig").split("\n", 1)
        path.write_text(header + f'\n\nconst FrameRig := preload("{FRAME_SCRIPT}")\n' + tail, encoding="utf-8")


if __name__ == "__main__":
    prepare(Path(sys.argv[1]).resolve())
