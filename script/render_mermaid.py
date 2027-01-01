"""Draw Mermaid diagrams to SVG, for bin/render_diagrams (sparc-1iq).

SPARC ships no Mermaid runtime: each diagram is drawn here, once, by a
developer, and committed. This script loads the pinned mermaid.min.js into a
blank page in the Chromium that tests/ui-smoke pins, and writes each diagram's
SVG.

    uv run --project tests/ui-smoke python -I script/render_mermaid.py

It takes no arguments. It reads tmp/diagrams/mermaid.min.js and
tmp/diagrams/jobs.json, which bin/render_diagrams writes, and writes
app/assets/images/diagrams/<name>.svg, all under the repository that holds this
script. jobs.json holds {"config": <mermaid.initialize options>, "font_family":
<css>, "mermaid_sha256": <hex>, "diagrams": [{"name", "text"}]}. A name is
lowercase letters and digits in hyphen-separated runs, so it can only name a
file in that one folder. Run bin/render_diagrams, not this.

Tests: tests/render_diagrams/test_render_mermaid.py.
"""

import hashlib
import json
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RENDER = "async ([id, text]) => (await mermaid.render(id, text)).svg"
NAME = re.compile(r"[a-z0-9]+(?:-[a-z0-9]+)*")
# A CSS font list as bin/render_diagrams writes it: names, quotes, commas, spaces.
FONT_FAMILY = re.compile(r"[A-Za-z0-9 ,\"'-]+")


def output_path(name, out_dir: Path) -> Path:
    """The SVG for a diagram name, which must name a file directly in out_dir."""
    if not isinstance(name, str) or not NAME.fullmatch(name):
        raise ValueError(f"not a diagram name: {name!r}")
    base = out_dir.resolve()
    path = (base / f"{name}.svg").resolve()
    if os.path.commonpath([base, path]) != str(base):
        raise ValueError(f"diagram name {name!r} leaves {base}")
    return path


def page_html(font_family: str) -> str:
    """A blank page in the font the SVG names, so the text is measured in it."""
    if not FONT_FAMILY.fullmatch(font_family):
        raise ValueError(f"not a font_family list: {font_family!r}")
    return (
        "<!doctype html><html><head><style>body { font-family: "
        + font_family
        + "; }</style></head><body></body></html>"
    )


def main(root: Path = ROOT, playwright=None) -> None:
    root = root.resolve()
    work = root / "tmp" / "diagrams"
    out_dir = root / "app" / "assets" / "images" / "diagrams"

    jobs = json.loads((work / "jobs.json").read_text(encoding="utf-8"))
    mermaid_js = (work / "mermaid.min.js").read_bytes()
    if hashlib.sha256(mermaid_js).hexdigest() != jobs["mermaid_sha256"]:
        sys.exit(f"{work / 'mermaid.min.js'}: sha256 is not the pinned one; "
                 "run bin/render_diagrams")

    # Every name is checked before anything is drawn, so a bad one writes nothing.
    html = page_html(jobs["font_family"])
    targets = [(d["name"], d["text"], output_path(d["name"], out_dir)) for d in jobs["diagrams"]]
    if os.path.commonpath([root, out_dir.resolve()]) != str(root):
        sys.exit(f"{out_dir} resolves outside {root}")

    if playwright is None:
        from playwright.sync_api import sync_playwright as playwright

    out_dir.mkdir(parents=True, exist_ok=True)
    with playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page()
        page.set_content(html)
        page.add_script_tag(content=mermaid_js.decode("utf-8"))
        page.evaluate("config => mermaid.initialize(config)", jobs["config"])
        for name, text, path in targets:
            svg = page.evaluate(RENDER, [name, text])
            path.write_text(svg + "\n", encoding="utf-8")
            print(f"drew {name}")
        browser.close()


if __name__ == "__main__":
    if len(sys.argv) != 1:
        print(f"render_mermaid.py takes no arguments\n{__doc__}", file=sys.stderr)
        sys.exit(2)
    main()
