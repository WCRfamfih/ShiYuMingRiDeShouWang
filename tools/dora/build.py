"""Build the standalone Dora project ZIP from a clean Godot import."""

import argparse
from pathlib import Path
import shutil
import subprocess
import tempfile
import uuid
import zipfile
from prepare_characters import prepare


ROOT = Path(__file__).resolve().parents[2]


def build(godot: str, output: Path) -> None:
    if not (ROOT / "tools/dora/overlay").is_dir():
        raise RuntimeError("Missing Dora animation overlay")
    output.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent, prefix="dora-build-") as temp:
        work = Path(temp)
        project = work / "GodotGame"
        for folder in ("assets", "scenes", "data", "scripts"):
            shutil.copytree(ROOT / folder, project / folder,
                            ignore=shutil.ignore_patterns(".trash", ".*.tmp"))
        shutil.copy2(ROOT / "default_bus_layout.tres", project)
        shutil.copytree(ROOT / "tools/dora/overlay", project, dirs_exist_ok=True)
        prepare(project)
        for extension in ("*.tscn", "*.gd"):
            for source in project.rglob(extension):
                if "RigbySkeleton2D" in source.read_text(encoding="utf-8-sig"):
                    raise RuntimeError(f"Native Rigby dependency in {source.relative_to(project)}")
        surfaces = project / "assets/fort/stage/surfaces"
        water = surfaces / "painted_current.gdshader"
        header, body = water.read_text(encoding="utf-8").split("\n", 1)
        water.write_text(header + "\n#define DORA_WATER 1\n" + body, encoding="utf-8")

        settings = (ROOT / "project.godot").read_text(encoding="utf-8")
        settings = settings.replace('[autoload]', '[autoload]\nDoraContactAO="*res://scripts/stage/dora_contact_ao.gd"', 1)
        settings = settings.replace("anti_aliasing/quality/use_taa=true", "anti_aliasing/quality/use_taa=false")
        settings = settings.replace('enabled=PackedStringArray("res://addons/modern_scene_brush/plugin.cfg")',
                                    'enabled=PackedStringArray()')
        # Embedded D3D12 runs Godot's Mobile renderer and manages its own device.
        # Avoid writing its shader cache into the mounted game project.
        settings = settings.replace('[rendering]', '[rendering]\nshader_compiler/shader_cache/enabled=false', 1)
        (project / "project.godot").write_text(settings, encoding="utf-8")
        preset = (ROOT / "export_presets.cfg").read_text(encoding="utf-8")
        preset = preset.replace('[preset.0]', '[preset.0]\ncustom_features="dora"\nscript_export_mode=0', 1)
        (project / "export_presets.cfg").write_text(preset, encoding="utf-8")

        pack = work / "game.pck"
        for action in (["--import"], ["--script", str(ROOT / "tools/dora/prepare_vertex_colors.gd")],
                       ["--export-pack", "Windows Desktop", str(pack)]):
            subprocess.run([godot, "--headless", "--audio-driver", "Dummy", "--path", str(project), *action], check=True)
        # Create the ZIP beside the destination so Windows inherits its public
        # folder permissions. Moving it out of TemporaryDirectory retains its private ACL.
        pending = output.with_name(f".{output.name}.{uuid.uuid4().hex}.tmp")
        try:
            with zipfile.ZipFile(pending, "x", zipfile.ZIP_DEFLATED, compresslevel=5) as bundle:
                bundle.write(pack, "game.pck")
                bundle.write(ROOT / "dora/init.lua", "init.lua")
                bundle.write(ROOT / "README.md", "README.md")
                bundle.write(ROOT / "LICENSE", "LICENSE")
                notice = "assets/fort/stage/surfaces/old_vilage_house_LICENSE.txt"
                bundle.write(ROOT / notice, notice)
            pending.replace(output)
        finally:
            pending.unlink(missing_ok=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--godot", default="godot", help="Godot 4.7.2 editor executable")
    parser.add_argument("output", type=Path, help="Destination .zip file, outside the Godot project")
    args = parser.parse_args()
    target = args.output.resolve()
    if target.suffix.lower() != ".zip" or target.is_relative_to(ROOT):
        parser.error("Use a .zip output path outside the project")
    build(args.godot, target)
