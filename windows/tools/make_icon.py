"""Makes the Windows icon from the iPhone app icon: rounded corners and real transparency.
Windows shows a blank default icon if the pictures inside the .ico have no alpha channel. Needs Pillow."""
from pathlib import Path
from PIL import Image, ImageDraw

root = Path(__file__).resolve().parents[2]
src = Image.open(root / "MP3Player/Assets.xcassets/AppIcon.appiconset/AppIcon.png").convert("RGBA")
mask = Image.new("L", src.size, 0)
ImageDraw.Draw(mask).rounded_rectangle((0, 0, src.width - 1, src.height - 1), radius=src.width * 0.225, fill=255)
src.putalpha(mask)
sizes = [16, 20, 24, 32, 40, 48, 64, 128, 256]
pics = [src.resize((s, s), Image.LANCZOS) for s in sizes]
# bitmap_format bmp: the classic format every part of Windows can read
pics[-1].save(root / "windows/ui/icon.ico", sizes=[(s, s) for s in sizes], append_images=pics[:-1], bitmap_format="bmp")
pics[-1].save(root / "windows/ui/icon.png")
