"""Bake material masks from the hand-drawn Rigby runtime atlases (Pillow required)."""

from pathlib import Path

from PIL import Image


RUNTIME = Path(__file__).resolve().parents[2] / "assets/character/story/runtime"
SKIN = (255, 0, 0)
HAIR = (0, 255, 0)
LENS = (0, 0, 255)
CLOTH = (0, 0, 0)


def paint_material(character, name, part):
    """Use the original layers, with a local selection for layers combining materials."""
    if character == "lin":
        if name == "图层 24":
            return Image.new("RGB", part.size, LENS)
        if name.startswith("图层 8"):
            return Image.new("RGB", part.size, SKIN)
        if name == "前发":
            return Image.new("RGB", part.size, HAIR)
        if name == "后发":
            return select_skin(part, HAIR, (220, 50, 530, 415), 14)
        if name in {"前手", "后手", "前腿", "后腿"}:
            return select_skin(part, CLOTH, part.getbbox(), 18)

    if character == "shen":
        if name.startswith("图层 3 副本"):
            return Image.new("RGB", part.size, SKIN)
        if name in {"图层 1", "图层 5"}:
            return Image.new("RGB", part.size, HAIR)

    if character == "npc":
        if name.startswith("face_") or name == "body_base":
            return Image.new("RGB", part.size, SKIN)
        if name.startswith("hair_"):
            return Image.new("RGB", part.size, HAIR)

    return Image.new("RGB", part.size, CLOTH)


def select_skin(part, base_material, bounds, red_difference):
    """The mixed layers use neutral hair/cloth and warm pink for exposed skin."""
    mask = Image.new("RGB", part.size, base_material)
    left, top, right, bottom = bounds
    source = part.load()
    target = mask.load()
    for y in range(top, bottom):
        for x in range(left, right):
            red, green, blue, alpha = source[x, y]
            if alpha and red > 135 and red - min(green, blue) >= red_difference:
                target[x, y] = SKIN
    return mask


def bake(character, divisor):
    original = RUNTIME / f"{character}.atlas"
    lines = original.read_text(encoding="utf-8").splitlines()
    source = Image.open(original.with_suffix(".png")).convert("RGBA")
    mask_size = tuple(size // divisor for size in source.size)
    atlas = Image.new("RGBA", mask_size)
    output = original.with_stem(f"{character}_material")
    layout = [output.with_suffix(".png").name, f"size: {mask_size[0]}, {mask_size[1]}", lines[2]]

    for name, bounds in zip(lines[3::2], lines[4::2], strict=True):
        if not bounds.startswith("bounds: "):
            raise ValueError(f"Unexpected atlas layout at {name}")
        x, y, width, height = (int(value) for value in bounds.removeprefix("bounds: ").split(", "))
        if any(value % divisor for value in (x, y, width, height)):
            raise ValueError(f"{character} cannot be downsampled evenly at {name}")
        part = source.crop((x, y, x + width, y + height))
        tile = paint_material(character, name, part)
        tile.putalpha(part.getchannel("A"))
        tile = tile.resize((width // divisor, height // divisor), Image.Resampling.BOX)
        atlas.paste(tile, (x // divisor, y // divisor))
        layout += [name, f"bounds: {x // divisor}, {y // divisor}, {tile.width}, {tile.height}"]

    atlas.save(output.with_suffix(".png"), optimize=True)
    output.write_text("\n".join(layout) + "\n", encoding="utf-8")


if __name__ == "__main__":
    for name, scale_divisor in (("lin", 2), ("shen", 2), ("npc", 1)):
        bake(name, scale_divisor)
