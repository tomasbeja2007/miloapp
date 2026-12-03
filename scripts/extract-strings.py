#!/usr/bin/env python3
"""Builds App/Resources/Localizable.xcstrings from user-facing literals in the Swift sources.

Xcode re-extracts and syncs the catalog on every build (SWIFT_EMIT_LOC_STRINGS=YES), so this is a
best-effort seed that makes the catalog complete and translation-ready from the first open.
Interpolations become %@ (strings) or %lld (counts/minutes), mirroring Xcode's key format.

Usage: python3 scripts/extract-strings.py
"""
import json
import pathlib
import re

ROOT = pathlib.Path(__file__).resolve().parent.parent
SOURCES = [ROOT / "App", ROOT / "Shared", ROOT / "Extensions"]
OUT = ROOT / "App/Resources/Localizable.xcstrings"

# Call sites whose first string literal is localizable.
PATTERNS = [
    r'Text\(\s*"((?:[^"\\]|\\.)*)"',
    r'Button\(\s*"((?:[^"\\]|\\.)*)"',
    r'Label\(\s*"((?:[^"\\]|\\.)*)"',
    r'Toggle\(\s*"((?:[^"\\]|\\.)*)"',
    r'Picker\(\s*"((?:[^"\\]|\\.)*)"',
    r'DatePicker\(\s*"((?:[^"\\]|\\.)*)"',
    r'TextField\(\s*"((?:[^"\\]|\\.)*)"',
    r'Stepper\(\s*"((?:[^"\\]|\\.)*)"',
    r'String\(localized:\s*"((?:[^"\\]|\\.)*)"',
    r'confirmationDialog\(\s*"((?:[^"\\]|\\.)*)"',
    r'Section\(\s*"((?:[^"\\]|\\.)*)"',
    r'\.alert\(\s*"((?:[^"\\]|\\.)*)"',
    r'step\(\d+,\s*"((?:[^"\\]|\\.)*)"',
    r'(?:title|message|subtitle|header|label|confirmTitle|confirmLabel|actionTitle|detail|badge|displayName|description)\s*:\s*"((?:[^"\\]|\\.)*)"',
    r'\.(?:configurationDisplayName|description|displayName)\(\s*"((?:[^"\\]|\\.)*)"',
    r'IntentDescription\(\s*"((?:[^"\\]|\\.)*)"',
    r'LocalizedStringResource\s*=\s*"((?:[^"\\]|\\.)*)"',
    r'return\s+"((?:[^"\\]|\\.)*)"',
    r'\?\s*"((?:[^"\\]|\\.)*)"\s*:\s*"(?:[^"\\]|\\.)*"',
    r'\?\s*"(?:[^"\\]|\\.)*"\s*:\s*"((?:[^"\\]|\\.)*)"',
    r'(?:toast|limitMessage)\s*=\s*(?:allDone\s*\?\s*)?"((?:[^"\\]|\\.)*)"',
    r'lines:\s*\[([^\]]*)\]',
]

NUMERIC_HINTS = re.compile(r"(count|minutes|Minutes|hours|days|streak|value|remaining|selectedCount|done|current|target|\.day\b|Int\(|index|week)", re.I)
SKIP = re.compile(r"^(sf:|milo|com\.|group\.|https?:|[A-Za-z0-9_.]+$)")


STRONG = ("Text", "Button", "Label", "Toggle", "Picker", "DatePicker", "TextField", "Stepper", "String", "confirmationDialog", "IntentDescription", "LocalizedStringResource", "\\.(?:config")


def to_key(literal: str, strong: bool = False) -> str | None:
    """Convert a Swift literal (with \\(…) interpolations) into an Xcode-style key."""
    out, i = [], 0
    while i < len(literal):
        if literal.startswith("\\(", i):
            depth, j = 1, i + 2
            while j < len(literal) and depth:
                depth += {"(": 1, ")": -1}.get(literal[j], 0)
                j += 1
            expr = literal[i + 2:j - 1]
            if expr.startswith("Text(") or expr.startswith("Image("):
                out.append("%@")
            elif NUMERIC_HINTS.search(expr) and "Text" not in expr and "name" not in expr.lower() and "title" not in expr.lower():
                out.append("%lld")
            else:
                out.append("%@")
            i = j
        elif literal.startswith("\\", i) and i + 1 < len(literal):
            out.append({"n": "\n", '"': '"', "\\": "\\"}.get(literal[i + 1], literal[i + 1]))
            i += 2
        else:
            out.append(literal[i])
            i += 1
    key = "".join(out)
    if not key.strip() or not re.search(r"[A-Za-z]", key):
        return None
    if not strong and " " not in key and (SKIP.match(key) and key == key.lower() or "." in key):
        return None
    return key


def main() -> None:
    keys: set[str] = set()
    for base in SOURCES:
        for f in base.rglob("*.swift"):
            src = f.read_text(encoding="utf-8")
            for pattern in PATTERNS:
                for m in re.finditer(pattern, src):
                    group = m.group(1)
                    if pattern.startswith("lines"):
                        for lit in re.findall(r'"((?:[^"\\]|\\.)*)"', group):
                            if (k := to_key(lit)):
                                keys.add(k)
                    elif (k := to_key(group, strong=pattern.startswith(STRONG) or pattern.startswith(r"\\.(?:config"))):
                        keys.add(k)
    # Keep the catalog in sync with an existing one (preserve manual translations).
    existing = {}
    if OUT.exists():
        try:
            existing = json.loads(OUT.read_text(encoding="utf-8")).get("strings", {})
        except json.JSONDecodeError:
            existing = {}
    strings = {}
    for key in sorted(keys):
        strings[key] = existing.get(key, {"extractionState": "manual"})
    catalog = {"sourceLanguage": "en", "strings": strings, "version": "1.0"}
    OUT.write_text(json.dumps(catalog, ensure_ascii=False, indent=2, sort_keys=True) + "\n", encoding="utf-8")
    print(f"{len(strings)} keys → {OUT.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
