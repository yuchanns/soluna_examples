"""Build conservative slice bounds for Voxel Courtyard. Run with uv run --with pillow."""
import re
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1] / "src/asset/voxel"


def bounds(name, layers):
    # Each row is eight horizontal slices. Odd texels hold normals and opacity.
    with Image.open(ROOT / (name + ".png")) as sheet:
        width = sheet.width // 16
        height = sheet.height // ((layers + 7) // 8)
        alpha = sheet.getchannel("A").point(lambda v: 255 if v > 2 else 0)
        for row in range((layers + 7) // 8):
            rects = []
            for col in range(min(layers - 8 * row, 8)):
                x, y = col * width * 2, row * height
                slab = alpha.crop((x, y, x + width * 2, y + height))
                # Nearest sampling at odd x selects the normal in each pair.
                rect = slab.resize((width, height), Image.Resampling.NEAREST).getbbox()
                if rect:
                    rects.append(rect)
            if not rects:
                yield 0
                continue
            left, top, right, bottom = zip(*rects)
            # Round outwards to two-texel units. Four six-bit fields fit one float.
            data = (min(left)//2, min(top)//2, (max(right)+1)//2, (max(bottom)+1)//2)
            assert max(data) < 64
            yield sum(x << (6*i) for i,x in enumerate(data))


def main():
    models = (ROOT / "scene.dl").read_text().split("frames :")[0]
    with (ROOT / "bounds.dl").open("w") as out:
        for layers, name in re.findall(r"layers : (\d+)\s*name : (\w+)", models):
            rects = list(bounds(name, int(layers)))
            assert len(rects) <= 20
            print(name, ": {", *rects, "}", file=out)


if __name__ == "__main__":
    main()
