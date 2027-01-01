"""UI smoke: diagrams draw from their committed SVG images (sparc-1iq).

SPARC ships no Mermaid runtime: each diagram is an SVG drawn ahead of time by
bin/render_diagrams and shown with <img> (DiagramLibrary). A request spec can
prove the markup; only a browser can prove the image actually decodes and
shows, under the strict CSP, in both themes, after a full load and after a
Turbo Drive visit from a page that has no diagram (the case a per-page script
most easily missed), and inside the help drawer.

Set SPARC_SMOKE_SHOTS_DIR to also save a screenshot of each case.

    uv run pytest test_diagrams_1iq.py --browser chromium
"""

from __future__ import annotations

import os
from pathlib import Path

import pytest

from helpers import assert_no_csp_violations, help_trigger, record_csp

pytestmark = pytest.mark.authenticated

PAGES = {
    "oscal-overview": "/oscal-overview",
    "guide-system-security-plans": "/help/system-security-plans",
}
DIAGRAM = "img.sparc-diagram"
SHOTS = os.environ.get("SPARC_SMOKE_SHOTS_DIR")


def use_theme(page, theme: str) -> None:
    """The layout reads the theme from localStorage before it paints."""
    page.add_init_script(f"localStorage.setItem('sparc-theme', '{theme}')")


def assert_diagram_drawn(page, where: str) -> None:
    img = page.locator(DIAGRAM).first
    img.scroll_into_view_if_needed()
    page.wait_for_function(
        "sel => { const i = document.querySelector(sel);"
        " return i && i.complete && i.naturalWidth > 0 }",
        arg=DIAGRAM,
        timeout=10000,
    )
    assert img.get_attribute("alt"), f"{where}: the diagram has no alt text"
    assert "/assets/diagrams/" in (img.get_attribute("src") or ""), f"{where}: not a committed SVG"
    assert page.locator(".mermaid").count() == 0, f"{where}: a Mermaid block was left in the page"


def shoot(page, name: str) -> None:
    if SHOTS:
        Path(SHOTS).mkdir(parents=True, exist_ok=True)
        page.locator(DIAGRAM).first.screenshot(path=str(Path(SHOTS) / f"{name}.png"))


@pytest.mark.parametrize("theme", ["light", "dark"])
@pytest.mark.parametrize("name", list(PAGES))
def test_diagram_draws_on_a_full_load(authed_page, base_url, name, theme):
    page = authed_page
    use_theme(page, theme)
    record_csp(page)
    page.goto(f"{base_url}{PAGES[name]}")

    assert page.evaluate("document.documentElement.getAttribute('data-bs-theme')") == theme
    assert_diagram_drawn(page, f"{name} ({theme})")
    assert_no_csp_violations(page, during=f"drawing the {name} diagram")
    shoot(page, f"{name}-{theme}-full")


@pytest.mark.parametrize("theme", ["light", "dark"])
@pytest.mark.parametrize("name", list(PAGES))
def test_diagram_draws_after_a_turbo_visit(authed_page, base_url, name, theme):
    page = authed_page
    use_theme(page, theme)
    record_csp(page)
    page.goto(f"{base_url}/")
    assert page.locator(DIAGRAM).count() == 0, "the starting page should have no diagram"
    # A marker on window survives a Turbo Drive visit and is lost on a full load.
    page.evaluate("path => { window.__sparcBeforeVisit = true; Turbo.visit(path) }", PAGES[name])
    page.wait_for_url(f"**{PAGES[name]}")

    assert page.evaluate("window.__sparcBeforeVisit === true"), (
        f"{name} was reached by a full load, not Turbo"
    )
    assert_diagram_drawn(page, f"{name} after a Turbo visit ({theme})")
    assert_no_csp_violations(page, during=f"a Turbo visit to {name}")
    shoot(page, f"{name}-{theme}-turbo")


def test_help_drawer_shows_the_diagram(authed_page, base_url):
    page = authed_page
    record_csp(page)
    page.goto(f"{base_url}/authorization_boundaries/new")
    help_trigger(page).click()
    page.wait_for_selector("#sparc-help-drawer.show .sparc-guide-content", timeout=5000)

    drawer = page.locator("#sparc-help-drawer")
    assert drawer.locator(DIAGRAM).count() == 1, "the drawer's guide should show its diagram"
    page.wait_for_function(
        "() => { const i = document.querySelector('#sparc-help-drawer img.sparc-diagram');"
        " return i && i.complete && i.naturalWidth > 0 }",
        timeout=10000,
    )
    assert_no_csp_violations(page, during="showing a diagram in the help drawer")
    shoot(page, "drawer")
