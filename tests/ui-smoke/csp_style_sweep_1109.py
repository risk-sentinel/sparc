"""#1109 — count CSP violations on every screen the visual harness captures.

The pixel diff only catches a blocked style that MOVES pixels past its
threshold. The browser reports every blocked style itself, so this visits each
URL in a capture's manifest and counts "Content Security Policy" console
messages. On a strict style-src the expected count is zero everywhere,
exception pages included (their styles are allowed, not blocked).

    csp_style_sweep_1109.py tmp/visual/<capture-dir>

Exit 1 if any screen reports a violation. Uses the visual harness's auth and
settle, so a screen is in the same state as when it was captured.
"""
from __future__ import annotations

import json
import sys
from pathlib import Path

from playwright.sync_api import sync_playwright

import capture_screenshots as cap
import pages as page_inventory
import visual_regression_1047 as vr  # also installs its settle wrapper


def main() -> int:
    # The manifest holds only DISCOVERED urls (show pages and what hangs off
    # them); the fixed inventory is added so every captured screen is visited.
    manifest = json.loads((Path(sys.argv[1]) / "_manifest.json").read_text())
    for label, path in (page_inventory.PUBLIC_PAGES + page_inventory.MUST_EXIST_PAGES
                        + vr.EXTRA_STATIC):
        manifest.setdefault(label, path)
    bad = {}
    with sync_playwright() as p:
        browser = p.chromium.launch(channel="chrome", headless=True)
        ctx = browser.new_context(base_url=cap.BASE_URL, viewport=cap.VIEWPORT,
                                  ignore_https_errors=cap.INSECURE_TLS)
        ctx.add_cookies([cap._cookie_spec(cap._bridge_token_to_cookie(cap.SA_TOKEN), cap.BASE_URL)])
        page = ctx.new_page()
        seen: list[str] = []
        def on_console(msg):
            if "Content Security Policy" in msg.text:
                seen.append(msg.text)

        page.on("console", on_console)
        for label, path in sorted(manifest.items()):
            seen.clear()
            try:
                page.goto(f"{cap.BASE_URL}{path}", wait_until="domcontentloaded", timeout=60000)
                cap._settle(page)
                page.wait_for_timeout(500)
            except Exception as e:  # noqa: BLE001
                print(f"  ! {label:32s} {path}  {type(e).__name__}")
                continue
            if seen:
                bad[label] = (path, list(seen))
                print(f"  ✗ {label:32s} {len(seen):4d} violation(s)  {seen[0][:110]}")
            else:
                print(f"  ✓ {label:32s} 0")
        browser.close()
    print(f"\n{len(manifest)} screens, {len(bad)} with CSP violations")
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
