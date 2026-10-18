from pathlib import Path
import re

manifest = Path("android/app/src/main/AndroidManifest.xml")
if not manifest.exists():
    raise SystemExit(f"Expected manifest not found: {manifest}")
text = manifest.read_text(encoding="utf-8")
permission = '<uses-permission android:name="android.permission.INTERNET" />'
if permission not in text:
    root = re.search(r"<manifest\b[^>]*>", text)
    if not root:
        raise SystemExit("Could not find manifest root.")
    text = text[:root.end()] + "\n    " + permission + text[root.end():]
text = re.sub(r'android:label="[^"]*"', 'android:label="Remort TV"', text, count=1)
manifest.write_text(text, encoding="utf-8")
print("Manifest configured.")
