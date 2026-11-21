#!/usr/bin/env python3
"""Builds the public download site from a signed APK (docs/RELEASES.md).

Runs in the CI `pages` job. It writes public/: the APK, version.json, a download page, and the QR code
of the page's stable address. Reads its inputs from the environment so nothing secret is a parameter:

  APK_PATH        the signed release APK
  VERSION_NAME    for example 0.1.0
  BUILD           the version code, a number that only ever grows
  PAGES_URL       the stable address of the site, without a trailing slash
  NOTES           one line shown with the update (the commit title)
  POLICY_PATH     mobile/update-policy.json
"""
import hashlib
import html
import json
import os
import pathlib
import shutil
import subprocess
import sys
from datetime import datetime, timezone


def main() -> int:
    apk = pathlib.Path(os.environ["APK_PATH"])
    version = os.environ["VERSION_NAME"]
    build = int(os.environ["BUILD"])
    site = os.environ["PAGES_URL"].rstrip("/")
    notes = os.environ.get("NOTES", "").strip()[:200]
    policy = json.loads(pathlib.Path(os.environ["POLICY_PATH"]).read_text(encoding="utf-8"))
    minimum = int(policy["minSupportedVersionCode"])
    if not site.startswith("https://"):
        print("PAGES_URL must be https.", file=sys.stderr)
        return 1
    if minimum > build:
        print(f"minSupportedVersionCode {minimum} is above this build {build}: nobody could use it.", file=sys.stderr)
        return 1

    out = pathlib.Path("public")
    shutil.rmtree(out, ignore_errors=True)
    out.mkdir()
    shutil.copyfile(apk, out / "clinics.apk")
    data = (out / "clinics.apk").read_bytes()
    digest = hashlib.sha256(data).hexdigest()

    document = {
        "schema": 1,
        "versionName": version,
        "versionCode": build,
        "minSupportedVersionCode": minimum,
        "apkUrl": f"{site}/clinics.apk",
        "sha256": digest,
        "sizeBytes": len(data),
        "releasedAt": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
        "notes": notes,
    }
    (out / "version.json").write_text(json.dumps(document, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")

    # The QR code holds the page address, which never changes, so a printed code stays valid.
    subprocess.run(["qrencode", "-t", "SVG", "-m", "2", "-s", "8", "-o", str(out / "qr.svg"), site + "/"], check=True)

    size_mb = len(data) / (1024 * 1024)
    (out / "index.html").write_text(f"""<!doctype html>
<html lang="ar" dir="rtl">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>تحميل دفتر العيادة</title>
<style>
  :root {{ color-scheme: light dark; --ink:#1b1d28; --muted:#6b7280; --primary:#2660d9; --bg:#f4f8fc; --card:#fff; }}
  @media (prefers-color-scheme: dark) {{ :root {{ --ink:#f2f4f8; --muted:#a3a9b5; --bg:#12151c; --card:#1c212b; }} }}
  body {{ margin:0; font-family: system-ui, "Noto Sans Arabic", sans-serif; background:var(--bg); color:var(--ink); }}
  main {{ max-width:520px; margin:0 auto; padding:24px 16px 48px; }}
  .card {{ background:var(--card); border-radius:20px; padding:24px; box-shadow:0 8px 24px rgba(38,96,217,.08); }}
  h1 {{ margin:0 0 4px; font-size:24px; }}
  p {{ line-height:1.7; margin:8px 0; }}
  .muted {{ color:var(--muted); font-size:14px; }}
  a.button {{ display:block; text-align:center; background:var(--primary); color:#fff; text-decoration:none;
    padding:16px; border-radius:999px; font-weight:700; margin:20px 0 8px; }}
  img {{ display:block; margin:16px auto 0; width:200px; height:200px; background:#fff; border-radius:12px; padding:8px; }}
  ol {{ padding-inline-start:20px; line-height:1.9; }}
  code {{ font-size:12px; word-break:break-all; }}
</style>
</head>
<body>
<main>
  <div class="card">
    <h1>دفتر العيادة</h1>
    <p class="muted">الإصدار {html.escape(version)} (رقم البناء {build}) · {size_mb:.1f} م.ب · أندرويد</p>
    {"<p>" + html.escape(notes) + "</p>" if notes else ""}
    <a class="button" href="clinics.apk" download>تحميل التطبيق</a>
    <p class="muted">عند التثبيت قد يسألك أندرويد السماح بالتثبيت من هذا المتصفح. هذا طبيعي لأن التطبيق ليس على متجر Google Play.</p>
    <ol>
      <li>اضغط «تحميل التطبيق» وانتظر انتهاء التنزيل.</li>
      <li>افتح الملف، وإن طُلب منك فاسمح بالتثبيت من هذا المتصفح.</li>
      <li>التحديثات لاحقًا من داخل التطبيق: المزيد › تحديث.</li>
    </ol>
    <img src="qr.svg" alt="رمز QR لهذه الصفحة" width="200" height="200">
    <p class="muted">رمز QR ثابت: يفتح هذه الصفحة دائمًا بآخر إصدار.</p>
    <p class="muted">بصمة الملف SHA-256:<br><code>{digest}</code></p>
  </div>
</main>
</body>
</html>
""", encoding="utf-8")
    print(f"Built {version} ({build}), {len(data)} bytes, sha256 {digest}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
