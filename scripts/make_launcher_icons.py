"""Writes the Android launcher icon and splash resources of both apps.

Original artwork: a white tooth on the brand colour. Run it again after changing a colour or the shape:

    python scripts/make_launcher_icons.py

Needs Python 3 and Pillow (only for the legacy PNGs, Android 7.x). Nothing is downloaded.
The colours follow packages/glass_ui (tokens.dart): brand = oklch(0.52, 0.20, hue) and the dark
background = oklch(0.165, 0.03, hue). The doctors' app uses the default brand hue 266 (royal blue);
the admin app uses hue 190 (teal) so the two icons differ on a phone's home screen.
"""
import math
import pathlib

from PIL import Image, ImageDraw

ROOT = pathlib.Path(__file__).resolve().parent.parent

# The tooth on the 108 x 108 adaptive-icon canvas. The launcher masks everything outside the middle 72
# units, and the safe zone is the middle 66, so the tooth (about 41 x 44 units) sits well inside it.
TOOTH_COMMANDS = [
    ("M", (54, 38)),
    ("C", (50, 33.5), (43, 32), (38.5, 35.5)),
    ("C", (34, 39), (33, 45), (34.5, 51)),
    ("C", (36, 57), (38, 60), (39, 66)),
    ("C", (40, 72), (41, 76), (44.5, 76)),
    ("C", (48, 76), (48.5, 70), (50, 65)),
    ("C", (51, 61), (52.5, 60), (54, 60)),
    ("C", (55.5, 60), (57, 61), (58, 65)),
    ("C", (59.5, 70), (60, 76), (63.5, 76)),
    ("C", (67, 76), (68, 72), (69, 66)),
    ("C", (70, 60), (72, 57), (73.5, 51)),
    ("C", (75, 45), (74, 39), (69.5, 35.5)),
    ("C", (65, 32), (58, 33.5), (54, 38)),
    ("Z",),
]


def path_data():
    out = []
    for command in TOOTH_COMMANDS:
        out.append(command[0] + " ".join(f"{x:g},{y:g}" for x, y in command[1:]))
    return " ".join(out)


def tooth_polygon(steps=24):
    points, current = [], (0.0, 0.0)
    for command in TOOTH_COMMANDS:
        if command[0] == "M":
            current = command[1]
            points.append(current)
        elif command[0] == "C":
            p0, p1, p2, p3 = current, command[1], command[2], command[3]
            for i in range(1, steps + 1):
                t = i / steps
                u = 1 - t
                points.append((
                    u**3 * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t**3 * p3[0],
                    u**3 * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t**3 * p3[1]))
            current = p3
    return points


def oklch(lightness, chroma, hue):
    """sRGB hex for an OKLCH colour, reducing chroma until it fits, as glass_ui's oklch() does."""
    c = chroma
    for _ in range(24):
        rgb = _linear(lightness, c, hue)
        if all(-0.0005 <= v <= 1.0005 for v in rgb):
            break
        c *= 0.92
    else:
        rgb = _linear(lightness, 0, hue)

    def encode(v):
        v = min(max(v, 0.0), 1.0)
        v = 12.92 * v if v <= 0.0031308 else 1.055 * v ** (1 / 2.4) - 0.055
        return round(v * 255)

    return tuple(encode(v) for v in rgb)


def _linear(l, c, h):
    a, b = c * math.cos(math.radians(h)), c * math.sin(math.radians(h))
    l_, m_, s_ = l + 0.3963377774 * a + 0.2158037573 * b, l - 0.1055613458 * a - 0.0638541728 * b, \
        l - 0.0894841775 * a - 1.2914855480 * b
    lc, mc, sc = l_ ** 3, m_ ** 3, s_ ** 3
    return (4.0767416621 * lc - 3.3077115913 * mc + 0.2309699292 * sc,
            -1.2684380046 * lc + 2.6097574011 * mc - 0.3413193965 * sc,
            -0.0041960863 * lc - 0.7034186147 * mc + 1.7076147010 * sc)


def hex_of(rgb):
    return "#%02X%02X%02X" % rgb


def legacy_png(size, background, round_shape):
    """The pre-Android-8 icon: the middle 72 of the 108 units, scaled to [size] pixels."""
    scale, work = 4, size * 4
    image = Image.new("RGBA", (work, work), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    if round_shape:
        draw.ellipse([0, 0, work - 1, work - 1], fill=background + (255,))
    else:
        draw.rounded_rectangle([0, 0, work - 1, work - 1], radius=int(work * 0.2), fill=background + (255,))
    unit = work / 72
    draw.polygon([((x - 18) * unit, (y - 18) * unit) for x, y in tooth_polygon()], fill=(255, 255, 255, 255))
    return image.resize((size, size), Image.LANCZOS)


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text, encoding="utf-8", newline="\n")


FOREGROUND = """<?xml version="1.0" encoding="utf-8"?>
<!-- The tooth of the launcher icon and the splash screen (scripts/make_launcher_icons.py). -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
    <path
        android:fillColor="%(fill)s"
        android:pathData="%(path)s" />
</vector>
"""

ADAPTIVE = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
"""

COLORS = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">%(light)s</color>
</resources>
"""

# The splash screen has a dark variant; the launcher icon keeps its brand colour in both modes.
SPLASH = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="splash_background">%(color)s</color>
</resources>
"""

# Before Android 12 the window background of the launch theme is the splash screen.
LAUNCH_BACKGROUND = """<?xml version="1.0" encoding="utf-8"?>
<!-- The splash screen before Android 12: the brand colour and the tooth. Removed when Flutter draws its first frame. -->
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:drawable="@color/splash_background" />
    <item
        android:drawable="@drawable/ic_launcher_foreground"
        android:gravity="center"
        android:width="216dp"
        android:height="216dp" />
</layer-list>
"""

# Android 12 and later draw the splash from these attributes and ignore windowBackground.
STYLES_V31 = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <style name="LaunchTheme" parent="@android:style/%(parent)s">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/splash_background</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/ic_launcher_foreground</item>
    </style>
    <style name="NormalTheme" parent="@android:style/%(parent)s">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
"""

STYLES_LIGHT = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Shown while the process starts, until Flutter draws its first frame. -->
    <style name="LaunchTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
    </style>
    <!-- The window behind the Flutter UI once it runs. -->
    <style name="NormalTheme" parent="@android:style/Theme.Light.NoTitleBar">
        <item name="android:windowBackground">?android:colorBackground</item>
    </style>
</resources>
"""

STYLES_NIGHT = STYLES_LIGHT.replace("Theme.Light.NoTitleBar", "Theme.Black.NoTitleBar")

SIZES = {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}


def build(app, hue, write_styles):
    res = ROOT / app / "android" / "app" / "src" / "main" / "res"
    light = oklch(0.52, 0.20, hue)
    dark = oklch(0.165, 0.03, hue)
    write(res / "drawable" / "ic_launcher_foreground.xml", FOREGROUND % {"fill": "#FFFFFFFF", "path": path_data()})
    write(res / "drawable" / "ic_launcher_monochrome.xml", FOREGROUND % {"fill": "#FF000000", "path": path_data()})
    write(res / "mipmap-anydpi-v26" / "ic_launcher.xml", ADAPTIVE)
    write(res / "mipmap-anydpi-v26" / "ic_launcher_round.xml", ADAPTIVE)
    write(res / "values" / "ic_launcher_background.xml", COLORS % {"light": hex_of(light)})
    write(res / "values" / "splash_background.xml", SPLASH % {"color": hex_of(light)})
    write(res / "values-night" / "splash_background.xml", SPLASH % {"color": hex_of(dark)})
    write(res / "drawable" / "launch_background.xml", LAUNCH_BACKGROUND)
    # drawable-v21 held a second copy of the template splash in the admin app; the one above now serves every version.
    old = res / "drawable-v21" / "launch_background.xml"
    if old.exists():
        old.unlink()
        old.parent.rmdir()
    write(res / "values-v31" / "styles.xml", STYLES_V31 % {"parent": "Theme.DeviceDefault.Light.NoActionBar"})
    write(res / "values-night-v31" / "styles.xml", STYLES_V31 % {"parent": "Theme.DeviceDefault.NoActionBar"})
    if write_styles:
        write(res / "values" / "styles.xml", STYLES_LIGHT)
        write(res / "values-night" / "styles.xml", STYLES_NIGHT)
    for density, size in SIZES.items():
        (res / f"mipmap-{density}").mkdir(parents=True, exist_ok=True)
        legacy_png(size, light, False).save(res / f"mipmap-{density}" / "ic_launcher.png", optimize=True)
        legacy_png(size, light, True).save(res / f"mipmap-{density}" / "ic_launcher_round.png", optimize=True)
    print(app, "brand", hex_of(light), "dark", hex_of(dark))


if __name__ == "__main__":
    build("mobile", 266.0, True)
    build("admin", 190.0, False)
