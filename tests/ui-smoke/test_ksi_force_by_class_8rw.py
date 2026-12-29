"""sparc-8rw — the force FedRAMP gives each KSI by class, in a browser.

The boundary's FedRAMP page, KSI tab, for a 20x Program Class B boundary
marks the six indicators Class B makes optional (MAY) and the other 40 MUST,
with the badge the rules tab uses. The KSI's catalog page lists its force for
each class. Both in light and dark, with no CSP violations.

Works on a throwaway boundary made through the API, removed afterwards; the
KSI catalog is the one the stack seeds from FedRAMP's rules.
"""

from __future__ import annotations

import pytest

from _api_setup import create_boundary, delete_doc, get_json, patch_json
from helpers import assert_no_csp_violations, record_csp

pytestmark = pytest.mark.authenticated

CLASS_B_OPTIONAL = {
    "KSI-CNA-EIS", "KSI-MLA-ALA", "KSI-MLA-EVC",
    "KSI-SVC-PRR", "KSI-SVC-RUD", "KSI-SVC-VCM",
}


@pytest.fixture
def boundary():
    b = create_boundary()
    try:
        r = patch_json(
            f"/api/v1/authorization_boundaries/{b['slug']}",
            {
                "authorization_boundary": {
                    "fedramp_enabled": True,
                    "fedramp_package_overview_uri": "https://provider.example/cpo.json",
                    "fedramp_package": {
                        "certification_type": "20x",
                        "certification_path": "Program",
                        "certification_class": "B",
                    },
                }
            },
        )
        assert r.status_code == 200, r.text
        yield b
    finally:
        delete_doc("authorization_boundaries", b["slug"])


def _set_theme(page, theme: str) -> None:
    page.evaluate("t => document.documentElement.setAttribute('data-bs-theme', t)", theme)


@pytest.mark.parametrize("theme", ["light", "dark"])
def test_ksi_tab_marks_class_b_optional_indicators(authed_page, base_url, boundary, theme):
    page = authed_page
    record_csp(page)
    page.goto(
        f"{base_url}/authorization_boundaries/{boundary['slug']}/fedramp?kind=ksi",
        wait_until="networkidle",
    )
    _set_theme(page, theme)

    entries = page.locator("[data-testid='fedramp-entry']")
    assert entries.count() == 46
    forces = {}
    for i in range(entries.count()):
        entry = entries.nth(i)
        badge = entry.locator("[data-testid='fedramp-entry-force']")
        assert badge.count() == 1, f"{entry.get_attribute('data-fedramp-rule')} has no force badge"
        assert badge.is_visible()
        forces[entry.get_attribute("data-fedramp-rule")] = badge.inner_text().strip()
    assert {k for k, f in forces.items() if f == "MAY"} == CLASS_B_OPTIONAL
    assert {f for k, f in forces.items() if k not in CLASS_B_OPTIONAL} == {"MUST"}
    assert_no_csp_violations(page, during=f"FedRAMP KSI tab ({theme})")


@pytest.mark.parametrize("theme", ["light", "dark"])
def test_ksi_catalog_page_lists_force_by_class(authed_page, base_url, theme):
    page = authed_page
    record_csp(page)
    catalogs = get_json("/api/v1/control_catalogs?per_page=200")  # get_json returns the data list
    ksi = next((c for c in catalogs if c.get("source") == "FedRAMP 20x"), None)
    assert ksi is not None, "the stack has no FedRAMP 20x KSI catalog"
    page.goto(
        f"{base_url}/control_catalogs/{ksi['slug']}/controls/ksi-svc-vcm",
        wait_until="networkidle",
    )
    _set_theme(page, theme)

    rows = page.locator("[data-testid='ksi-force-by-class'] [data-ksi-class]")
    got = {
        rows.nth(i).get_attribute("data-ksi-class"):
            rows.nth(i).locator(".badge").inner_text().strip()
        for i in range(rows.count())
    }
    assert got == {"A": "MAY", "B": "MAY", "C": "MUST", "D": "MUST"}
    assert page.locator("[data-testid='ksi-force-by-class']").is_visible()
    assert_no_csp_violations(page, during=f"KSI catalog page ({theme})")
