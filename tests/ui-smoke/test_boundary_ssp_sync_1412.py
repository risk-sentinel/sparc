"""UI smoke: the boundary and its SSP stay in step (#1412).

The reported flow, in Chrome with zero CSP violations: a user sets the C/I/A
objectives and an information type (including availability and an adjusted
value) on SSP Enrich, saves, returns to the boundary, and its readiness
(adoption guide) classification row shows the categorization they entered.
And the other direction: a value changed on the boundary appears on the SSP's
Enrich page.

The boundary and SSP are created through the API and deleted afterwards.
Selectors verified against app/views/ssp_documents/enrich.html.erb,
ssp_documents/_information_type_fields.html.erb and
authorization_boundaries/_readiness.html.erb.
"""

from __future__ import annotations

import pytest
from playwright.sync_api import expect

from _api_setup import create_boundary, create_ssp, delete_doc, patch_json
from helpers import assert_no_csp_violations, record_csp

pytestmark = pytest.mark.authenticated

EDITED = "Edited on the boundary (#1412)"


@pytest.fixture
def boundary_with_ssp():
    boundary = create_boundary()
    ssp = create_ssp(boundary["id"])
    try:
        yield boundary, ssp
    finally:
        delete_doc("ssp_documents", ssp["slug"])
        delete_doc("authorization_boundaries", boundary["slug"])


def _classification_row(page):
    return page.locator("[data-readiness-row='classification']")


def test_enrich_reaches_the_adoption_guide(authed_page, base_url, boundary_with_ssp):
    boundary, ssp = boundary_with_ssp
    page = authed_page
    record_csp(page)

    page.goto(f"{base_url}/authorization_boundaries/{boundary['slug']}")
    page.wait_for_load_state("domcontentloaded")
    expect(_classification_row(page)).to_contain_text("No system categorization")

    page.goto(f"{base_url}/ssp_documents/{ssp['slug']}/enrich")
    page.wait_for_load_state("domcontentloaded")
    page.locator("summary", has_text="Security Levels").click()  # a collapsed <details>
    page.select_option("#ssp_document_security_objective_confidentiality", "fips-199-high")
    page.select_option("#ssp_document_security_objective_integrity", "fips-199-moderate")
    page.select_option("#ssp_document_security_objective_availability", "fips-199-low")

    page.locator("summary", has_text="Information Types").click()
    page.locator("[data-action='ssp-enrich#addInfoType']").click()
    entry = page.locator("#info-types-container [data-testid=info-type-entry]").last
    entry.get_by_label("Information Type Title").fill("Mission data")
    entry.get_by_label("Information Type Description").fill("Operational records")
    entry.get_by_label("Confidentiality (provisional)").select_option("fips-199-moderate")
    entry.get_by_label("Confidentiality (adjusted)").select_option("fips-199-high")
    entry.get_by_label("Confidentiality adjustment reason").fill("Aggregation raises the impact")
    entry.get_by_label("Integrity (provisional)").select_option("fips-199-moderate")
    entry.get_by_label("Availability (provisional)").select_option("fips-199-low")

    page.get_by_role("button", name="Save Enrichment Data").click()
    # v2 (#1340): a good save stays on Enrich, where you were, with a notice.
    expect(page.get_by_text("SSP enrichment data saved.")).to_be_visible(timeout=15000)

    page.goto(f"{base_url}/authorization_boundaries/{boundary['slug']}")
    page.wait_for_load_state("domcontentloaded")
    row = _classification_row(page)
    expect(row).to_contain_text("High (high water mark)")
    expect(row).not_to_contain_text("CONTRADICT")
    assert_no_csp_violations(page, during="enrich -> boundary readiness")


def test_a_boundary_edit_shows_on_enrich(authed_page, base_url, boundary_with_ssp):
    boundary, ssp = boundary_with_ssp
    page = authed_page
    record_csp(page)

    r = patch_json(
        f"/api/v1/authorization_boundaries/{boundary['id']}",
        {"authorization_boundary": {"authorization_boundary_description": EDITED}},
    )
    assert r.status_code == 200, r.text

    page.goto(f"{base_url}/ssp_documents/{ssp['slug']}/enrich")
    page.wait_for_load_state("domcontentloaded")
    expect(page.locator("#ssp_document_authorization_boundary_description")).to_have_value(EDITED)
    assert_no_csp_violations(page, during="boundary edit -> enrich")
