#!/usr/bin/env python3
"""Blind-build consistency checks (no Xcode needed).

Cross-checks names between code, resources and project.yml:
  • image assets referenced in code exist in an asset catalog
  • bundled resource files referenced by name exist
  • fonts listed in UIAppFonts exist and the PostScript names used in code match
  • StoreKit product IDs in Brand.swift match Milo.storekit
  • extension principal classes / @main types exist
  • App Group key + entitlements are wired for every target
  • app-only symbols are not used from extension/shared sources (target membership)
  • literal Text/Button/Label keys exist in Localizable.xcstrings
  • braces/brackets/parens balance in every Swift file
Exit code 1 if any check fails.

Usage: python3 scripts/check-consistency.py
"""
import json
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
failures: list[str] = []
warnings: list[str] = []


def swift_files(*dirs):
    for d in dirs:
        yield from (ROOT / d).rglob("*.swift")


def strip_strings_and_comments(src: str) -> str:
    """Removes string literals and comments (good enough for brace counting)."""
    out, i, n = [], 0, len(src)
    while i < n:
        if src.startswith("//", i):
            j = src.find("\n", i)
            i = n if j < 0 else j
        elif src.startswith("/*", i):
            j = src.find("*/", i + 2)
            i = n if j < 0 else j + 2
        elif src.startswith('"""', i):
            j = src.find('"""', i + 3)
            i = n if j < 0 else j + 3
        elif src[i] == '"':
            j, depth = i + 1, 0
            while j < n:
                if src[j] == "\\" and j + 1 < n and src[j + 1] == "(":
                    depth += 1
                    j += 2
                    continue
                if depth and src[j] == ")":
                    depth -= 1
                elif src[j] == "\\":
                    j += 1
                elif src[j] == '"' and depth == 0:
                    break
                j += 1
            i = j + 1
        else:
            out.append(src[i])
            i += 1
    return "".join(out)


# 1. Brace balance ---------------------------------------------------------------
for f in swift_files("App", "Shared", "Extensions", "MiloCore"):
    code = strip_strings_and_comments(f.read_text(encoding="utf-8"))
    for o, c in ("{}", "()", "[]"):
        if code.count(o) != code.count(c):
            failures.append(f"unbalanced {o}{c} in {f.relative_to(ROOT)}: {code.count(o)} vs {code.count(c)}")

# 2. Image assets ----------------------------------------------------------------
asset_names = {p.stem for p in ROOT.rglob("*.imageset")} | {p.stem for p in ROOT.rglob("*.colorset")} | {p.stem for p in ROOT.rglob("*.appiconset")}
for f in swift_files("App", "Shared", "Extensions"):
    src = f.read_text(encoding="utf-8")
    for name in re.findall(r'UIImage\(named:\s*"([^"]+)"', src) + re.findall(r'\bImage\("([^"]+)"', src) + re.findall(r'\bColor\("([^"]+)"', src):
        if name not in asset_names:
            failures.append(f"missing asset '{name}' referenced in {f.relative_to(ROOT)}")
yml = (ROOT / "project.yml").read_text(encoding="utf-8")
for name in re.findall(r"UIColorName:\s*(\S+)", yml) + re.findall(r"ASSETCATALOG_COMPILER_APPICON_NAME:\s*(\S+)", yml):
    if name not in asset_names:
        failures.append(f"project.yml references missing asset '{name}'")

# 3. Bundle resources referenced by name ------------------------------------------
for f in swift_files("App"):
    src = f.read_text(encoding="utf-8")
    for name, ext in re.findall(r'forResource:\s*"([^"]+)",\s*withExtension:\s*"([^"]+)"', src):
        if not list(ROOT.glob(f"App/**/{name}.{ext}")):
            failures.append(f"bundled resource {name}.{ext} not found (used in {f.relative_to(ROOT)})")
# Optional sound slots are allowed to be missing:
for name in ("birds", "lofi"):
    if not list(ROOT.glob(f"App/Resources/Sounds/{name}.m4a")):
        warnings.append(f"optional sound slot Sounds/{name}.m4a is empty (tile hidden at runtime)")

# 4. Fonts ------------------------------------------------------------------------
fonts_in_plist = re.findall(r"-\s*(InstrumentSerif-[A-Za-z]+\.ttf)", yml)
for font in fonts_in_plist:
    path = ROOT / "App/Resources/Fonts" / font
    if not path.exists():
        failures.append(f"UIAppFonts lists {font} but the file is missing")
typography = (ROOT / "Shared/Design/Typography.swift").read_text(encoding="utf-8")
ps_names = set(re.findall(r'"(InstrumentSerif-[A-Za-z]+)"', typography))
try:
    out = subprocess.run(["fc-scan", "--format", "%{postscriptname}\n", *map(str, (ROOT / "App/Resources/Fonts").glob("*.ttf"))],
                         capture_output=True, text=True, check=False).stdout.split()
    for ps in ps_names:
        if ps not in out:
            failures.append(f"PostScript name {ps} not found in bundled fonts ({out})")
except FileNotFoundError:
    warnings.append("fc-scan not available; skipped PostScript name check")

# 5. Product IDs ------------------------------------------------------------------
brand = (ROOT / "App/Brand.swift").read_text(encoding="utf-8")
brand_ids = set(re.findall(r'static let \w+ = "(milo\.pro[^"]*)"', brand))
storekit = json.loads((ROOT / "App/Resources/Milo.storekit").read_text(encoding="utf-8"))
sk_ids = {s["productID"] for g in storekit["subscriptionGroups"] for s in g["subscriptions"]}
if brand_ids != sk_ids:
    failures.append(f"product IDs differ: Brand={sorted(brand_ids)} storekit={sorted(sk_ids)}")

# 6. Extension principal classes / entry points -----------------------------------
for cls in re.findall(r"NSExtensionPrincipalClass:\s*\$\(PRODUCT_MODULE_NAME\)\.(\w+)", yml):
    if not any(re.search(rf"class {cls}\b", f.read_text(encoding='utf-8')) for f in swift_files("Extensions")):
        failures.append(f"principal class {cls} not defined in Extensions/")
for target_dir in ("Extensions/MiloReport", "Extensions/MiloWidgets"):
    if not any("@main" in f.read_text(encoding="utf-8") for f in swift_files(target_dir)):
        failures.append(f"no @main entry point in {target_dir}")

# 7. App Group / entitlements -------------------------------------------------------
targets = re.split(r"\n  (\w+):\n    type:", yml)
for name in ("Milo", "MiloMonitor", "MiloShield", "MiloShieldAction", "MiloReport", "MiloWidgets"):
    block = yml.split(f"\n  {name}:\n", 1)[-1].split("\n  # ──", 1)[0]
    if "MiloAppGroup: group.$(MILO_BUNDLE_PREFIX)" not in block:
        failures.append(f"{name}: Info.plist lacks MiloAppGroup")
    if "- group.$(MILO_BUNDLE_PREFIX)" not in block:
        failures.append(f"{name}: entitlements lack the App Group")
    if name != "MiloWidgets" and "com.apple.developer.family-controls: true" not in block:
        failures.append(f"{name}: missing family-controls entitlement")

# 8. Target membership: app-only symbols must not leak into extensions -------------
APP_ONLY = ["FocusSessionEngine", "TaskSync", "AppRouter", "AppSettings", "MiloStore", "TaskRepository",
            "EntitlementManager", "MilestoneService", "StatsService", "NotificationService", "SoundEngine",
            "Haptics", "Space\\.", "Radius\\.", "Motion\\.", "GlassSurface", "glassBackground", "BlockSync"]
for d in ("Shared/Core", "Shared/Design", "Shared/ScreenTime", "Shared/Report", "Shared/Intents", "Extensions"):
    for f in swift_files(d):
        src = f.read_text(encoding="utf-8")
        # Remove app-only guarded regions.
        src = re.sub(r"#if !MILO_WIDGET_EXTENSION.*?#endif", "", src, flags=re.S)
        code = strip_strings_and_comments(src)
        for sym in APP_ONLY:
            if re.search(rf"\b{sym}", code):
                failures.append(f"{f.relative_to(ROOT)} uses app-only symbol {sym.rstrip(chr(92)+'.')} (not compiled into extensions)")

# 9. String catalog coverage -------------------------------------------------------
catalog = json.loads((ROOT / "App/Resources/Localizable.xcstrings").read_text(encoding="utf-8"))["strings"]
missing = set()
for f in swift_files("App", "Shared", "Extensions"):
    for lit in re.findall(r'(?:Text|Button|Label|Toggle|TextField)\(\s*"([^"\\]+)"', f.read_text(encoding="utf-8")):
        if lit not in catalog and re.search(r"[A-Za-z]", lit):
            missing.add(lit)
for m in sorted(missing):
    failures.append(f"string not in catalog: {m!r} (run scripts/extract-strings.py)")

for w in warnings:
    print("warning:", w)
if failures:
    print("\n".join("FAIL: " + f for f in failures))
    sys.exit(1)
print("All consistency checks passed.")
