"""#1447: every run of text on the blue gradient header meets WCAG AA.

axe cannot judge text over a gradient. It reports those nodes as "needs
review" and passes the page, which is how translucent labels at 2-3:1 and
coloured counts at 1.3-1.5:1 shipped. So this check measures what a reader
sees. For each text run inside `.sparc-gradient-header` it hides the text,
screenshots exactly the boxes the text occupies, and compares the text's
computed colour (composited when translucent) with every pixel behind it. The
lowest ratio must reach 4.5:1, or 3.0:1 for large text (>= 24px, or >= 18.66px
bold). Both themes.
"""

from __future__ import annotations

import base64
import re

import pytest

from helpers import first_show_href

# Hide the text through the CSSOM (element.style), which the app's CSP allows;
# an injected <style> tag would be refused. The app sets no inline styles under
# that CSP, so removing the properties afterwards restores the page.
HIDE_JS = r"""
(el, hide) => {
  for (const e of [el, ...el.querySelectorAll('*')]) {
    for (const p of ['color', '-webkit-text-fill-color', 'text-shadow']) {
      if (hide) e.style.setProperty(p, p === 'text-shadow' ? 'none' : 'transparent', 'important');
      else e.style.removeProperty(p);
    }
  }
}
"""

# The text boxes inside the header, with the computed colour and font of the
# element that owns each run.
COLLECT_JS = r"""
(el) => {
  const out = [];
  const walker = document.createTreeWalker(el, NodeFilter.SHOW_TEXT);
  let n;
  while ((n = walker.nextNode())) {
    if (!n.textContent.trim()) continue;
    const owner = n.parentElement;
    const cs = getComputedStyle(owner);
    if (cs.visibility === 'hidden' || cs.display === 'none') continue;
    // Screen-reader-only text (.visually-hidden) sits in a 1px box with its
    // overflow clipped; its text rects still report full size. Nobody sees it.
    let clipped = false;
    for (let a = owner; a && a !== el.parentElement; a = a.parentElement) {
      const r = a.getBoundingClientRect();
      const tiny = r.width <= 1 || r.height <= 1;
      if (tiny && getComputedStyle(a).overflow !== 'visible') { clipped = true; break; }
    }
    if (clipped) continue;
    const range = document.createRange();
    range.selectNodeContents(n);
    for (const r of range.getClientRects()) {
      if (r.width < 2 || r.height < 2) continue;
      out.push({ x: r.left, y: r.top, w: r.width, h: r.height,
                 text: n.textContent.trim().slice(0, 40), color: cs.color,
                 size: parseFloat(cs.fontSize), weight: parseInt(cs.fontWeight, 10) });
    }
  }
  return out;
}
"""

PIXELS_JS = r"""
async (b64) => {
  const img = new Image();
  img.src = 'data:image/png;base64,' + b64;
  await img.decode();
  const c = document.createElement('canvas');
  c.width = img.width; c.height = img.height;
  const ctx = c.getContext('2d');
  ctx.drawImage(img, 0, 0);
  const d = ctx.getImageData(0, 0, c.width, c.height).data;
  const px = [];
  for (let i = 0; i < c.width * c.height; i++) px.push([d[i*4], d[i*4+1], d[i*4+2]]);
  return px;
}
"""


def _rgba(css: str) -> tuple[float, float, float, float]:
    nums = [float(x) for x in re.findall(r"[\d.]+", css)]
    return (nums[0], nums[1], nums[2], nums[3] if len(nums) > 3 else 1.0)


def _luminance(rgb) -> float:
    def ch(c):
        c = c / 255.0
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    r, g, b = rgb
    return 0.2126 * ch(r) + 0.7152 * ch(g) + 0.0722 * ch(b)


def _ratio(fg, bg) -> float:
    hi, lo = sorted((_luminance(fg), _luminance(bg)), reverse=True)
    return (hi + 0.05) / (lo + 0.05)


def _over(fg, bg):
    r, g, b, a = fg
    return tuple(a * f + (1 - a) * k for f, k in zip((r, g, b), bg, strict=True))


# v2: the home page has no gradient header; the section summary is on the
# classic boundary list (the default is the organization's Boundaries tab,
# which has none), a converter and a CDEF coverage result.
SCREENS = [
    ("section summary (boundaries)", "/authorization_boundaries?classic=1"),
    ("section summary (converter)", ("/converters", "/converters")),
    ("section summary (CDEF coverage)", ("/cdef_coverage", "/cdef_coverage")),
    ("POA&M document", ("/poam_documents", "/poam_documents")),
    ("SAP document", ("/sap_documents", "/sap_documents")),
]


def _measure_headers(page, pixels) -> list[dict]:
    rows = []
    headers = page.locator(".sparc-gradient-header")
    for h in range(headers.count()):
        header = headers.nth(h)
        if not header.is_visible():
            continue
        header.scroll_into_view_if_needed()
        runs = header.evaluate(COLLECT_JS)
        header.evaluate(HIDE_JS, True)
        page.wait_for_timeout(100)
        for run in runs:
            png = page.screenshot(clip={"x": run["x"], "y": run["y"],
                                        "width": run["w"], "height": run["h"]})
            behind = pixels.evaluate(PIXELS_JS, base64.b64encode(png).decode())
            fg = _rgba(run["color"])
            worst = min(_ratio(_over(fg, bg), bg) for bg in behind)
            large = run["size"] >= 24 or (run["size"] >= 18.66 and run["weight"] >= 700)
            rows.append({**run, "need": 3.0 if large else 4.5, "min": round(worst, 2)})
        header.evaluate(HIDE_JS, False)
    return rows


@pytest.mark.parametrize("theme", ["light", "dark"])
@pytest.mark.parametrize("label,target", SCREENS, ids=[s[0] for s in SCREENS])
def test_gradient_header_text_meets_aa(authed_page, context, label, target, theme):
    page = authed_page
    page.set_viewport_size({"width": 1440, "height": 900})
    if isinstance(target, tuple):
        path = first_show_href(page, *target)
        if path is None:
            pytest.skip(f"{label}: no document on {target[0]} to open")
    else:
        path = target
    resp = page.goto(path)
    assert resp and resp.status < 400, f"{label}: {path} returned {resp and resp.status}"
    page.wait_for_load_state("networkidle")
    page.evaluate("t => document.documentElement.setAttribute('data-bs-theme', t)", theme)
    page.wait_for_timeout(300)

    pixels = context.new_page()
    try:
        rows = _measure_headers(page, pixels)
    finally:
        pixels.close()

    assert rows, f"{label}: no text found on a .sparc-gradient-header at {path}"
    failing = [r for r in rows if r["min"] < r["need"]]
    assert not failing, (
        f"{label} ({theme}), {path}: {len(failing)} of {len(rows)} text runs below AA:\n"
        + "\n".join(f"  '{r['text']}' {r['color']} {r['size']}px/{r['weight']}: "
                    f"{r['min']} < {r['need']}" for r in failing)
    )
