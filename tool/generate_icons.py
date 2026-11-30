"""Generate platform icons from assets/branding/logo.png (requires Pillow)."""

from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = Image.open(ROOT / "assets/branding/logo.png").convert("RGBA")


def png(path: str, size: int, *, inset: float = 1.0) -> None:
    image = SOURCE.resize((round(size * inset),) * 2, Image.Resampling.LANCZOS)
    if inset != 1.0:
        canvas = Image.new("RGBA", (size, size), "#111111")
        offset = (size - image.width) // 2
        canvas.alpha_composite(image, (offset, offset))
        image = canvas
    target = ROOT / path
    target.parent.mkdir(parents=True, exist_ok=True)
    image.save(target, optimize=True)


for density, scale in {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}.items():
    base = "android/app/src/main/res"
    png(f"{base}/mipmap-{density}/ic_launcher.png", round(48 * scale))
    # Keep the artwork inside Android's 72 dp adaptive-icon safe area.
    png(f"{base}/mipmap-{density}/ic_launcher_foreground.png", round(108 * scale), inset=2 / 3)
    png(f"{base}/drawable-{density}/launch_logo.png", round(96 * scale))

png("web/favicon.png", 32)
png("web/icons/apple-touch-icon.png", 180)
for size in (192, 512):
    png(f"web/icons/Icon-{size}.png", size)
    png(f"web/icons/Icon-maskable-{size}.png", size, inset=0.8)

png("linux/runner/resources/app_icon.png", 256)
icon = ROOT / "windows/runner/resources/app_icon.ico"
SOURCE.save(icon, sizes=[(size, size) for size in (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)])
print("Updated Android, Web, Linux and Windows icons.")
