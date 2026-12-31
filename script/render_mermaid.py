"""Draw Mermaid diagrams to SVG, for bin/render_diagrams (sparc-1iq).

SPARC ships no Mermaid runtime: each diagram is drawn here, once, by a
developer, and committed. This script loads the pinned mermaid.min.js (already
checked against its sha256 by bin/render_diagrams) into a blank page in the
Chromium that tests/ui-smoke pins, and writes each diagram's SVG.

    uv run --project tests/ui-smoke python -I script/render_mermaid.py MERMAID_JS JOBS_JSON

JOBS_JSON holds {"config": <mermaid.initialize options>, "font_family": <css>,
"diagrams": [{"name", "text", "out"}]}. Run bin/render_diagrams, not this.
"""

import json
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

RENDER = "async ([id, text]) => (await mermaid.render(id, text)).svg"


def main(mermaid_js: str, jobs_path: str) -> None:
    jobs = json.loads(Path(jobs_path).read_text(encoding="utf-8"))
    with sync_playwright() as p:
        browser = p.chromium.launch()
        page = browser.new_page()
        # The text is measured in this font, so the page uses the one the SVG names.
        page.set_content(
            "<!doctype html><html><head><style>body { font-family: "
            + jobs["font_family"]
            + "; }</style></head><body></body></html>"
        )
        page.add_script_tag(content=Path(mermaid_js).read_text(encoding="utf-8"))
        page.evaluate("config => mermaid.initialize(config)", jobs["config"])
        for diagram in jobs["diagrams"]:
            svg = page.evaluate(RENDER, [diagram["name"], diagram["text"]])
            Path(diagram["out"]).write_text(svg + "\n", encoding="utf-8")
            print(f"drew {diagram['name']}")
        browser.close()


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
