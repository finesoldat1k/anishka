#!/usr/bin/env python3
"""Check local links, document navigation, and gallery PNGs with the standard library."""

from __future__ import annotations

import re
import struct
import sys
import unicodedata
from pathlib import Path
from urllib.parse import unquote, urlsplit

ROOT = Path(__file__).resolve().parent.parent
DOCUMENTS = sorted({
    ROOT / "README.md",
    ROOT / "CONTRIBUTING.md",
    ROOT / "assets/voiceovers/README.md",
    *ROOT.joinpath("docs").rglob("*.md"),
    *ROOT.joinpath("third_party").glob("*/PATCHES.md"),
})


def markdown_text(path: Path) -> str:
    return re.sub(r"^```.*?^```\s*$", "", path.read_text(encoding="utf-8"), flags=re.M | re.S)


def anchors(path: Path) -> set[str]:
    used: dict[str, int] = {}
    result = set()
    for heading in re.findall(r"^#{1,6}\s+(.+?)\s*#*\s*$", markdown_text(path), re.M):
        heading = re.sub(r"<[^>]*>", "", heading).strip().lower()
        slug = "".join(character for character in heading
                       if character in " -_" or unicodedata.category(character)[0] in "LN")
        slug = slug.replace(" ", "-")
        count = used.get(slug, 0)
        used[slug] = count + 1
        result.add(f"{slug}-{count}" if count else slug)
    return result


def main() -> int:
    errors = []
    checked = 0
    linked_images = set()
    navigation = {document: set() for document in DOCUMENTS}
    for document in DOCUMENTS:
        text = markdown_text(document)
        targets = re.findall(r"\]\(([^\s)]+)(?:\s+[^)]*)?\)", text)
        targets += re.findall(r"(?:src|href)=[\"']([^\"']+)[\"']", text)
        for raw in targets:
            raw = raw.strip("<>")
            parsed = urlsplit(raw)
            if parsed.scheme or parsed.netloc:
                continue
            target = (document.parent / unquote(parsed.path)).resolve() if parsed.path else document
            checked += 1
            location = document.relative_to(ROOT)
            if not target.exists():
                errors.append(f"{location}: missing target {raw}")
                continue
            if parsed.fragment and target.suffix == ".md" and unquote(parsed.fragment) not in anchors(target):
                errors.append(f"{location}: missing heading {raw}")
            if target in navigation:
                navigation[document].add(target)
            if target.suffix == ".png":
                linked_images.add(target)

    reachable = set()
    pending = [ROOT / "README.md"]
    while pending:
        document = pending.pop()
        if document in reachable:
            continue
        reachable.add(document)
        pending.extend(navigation.get(document, ()))
    for document in DOCUMENTS:
        if document not in reachable:
            errors.append(f"Unreachable document: {document.relative_to(ROOT)}")

    gallery = ROOT / "docs/screenshots"
    images = sorted(gallery.glob("*.png"))
    for image in images:
        with image.open("rb") as stream:
            header = stream.read(24)
        if len(header) < 24 or header[:8] != b"\x89PNG\r\n\x1a\n" or header[12:16] != b"IHDR":
            errors.append(f"Invalid PNG: {image.relative_to(ROOT)}")
            continue
        width, height = struct.unpack(">II", header[16:24])
        if width < 300 or height < 240:
            errors.append(f"Unexpected screenshot size: {image.name} {width}x{height}")
        if image.resolve() not in linked_images:
            errors.append(f"Unlinked screenshot: {image.relative_to(ROOT)}")

    if errors:
        print("\n".join(errors), file=sys.stderr)
        return 1
    print(f"Documentation OK: {len(DOCUMENTS)} Markdown files, {checked} local links, {len(images)} screenshots.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
