"""sparc-8gw — the VDR/VER migration Progress Report (Mini-SDR), in a browser.

On the boundary's FedRAMP page, the Progress Report card lists what FedRAMP
still needs and offers no download until every VDR/VER rule is answered. With
the rules answered (through the API), one rule's corrective action plan, risk
and compensations are recorded through its form, and the report is
downloaded as JSON and as FedRAMP's CSV, each named with the rules release
and carrying that plan. Every step checks for CSP violations.

Works on a throwaway boundary made through the API, with FedRAMP on, a 20x
Program Class B profile, and the provider name, service name and FedRAMP ID
the report names; removed afterwards.
"""

from __future__ import annotations

import csv
import json

import pytest

from _api_setup import (
    answer_vdr_rules,
    create_boundary,
    delete_doc,
    fedramp_rules_version,
    patch_json,
)
from helpers import assert_no_csp_violations, record_csp

pytestmark = pytest.mark.authenticated

RULE = "VER-EVA-ELX"


@pytest.fixture
def boundary():
    b = create_boundary()
    try:
        r = patch_json(
            f"/api/v1/authorization_boundaries/{b['slug']}",
            {
                "authorization_boundary": {
                    "fedramp_enabled": True,
                    "fedramp_package": {
                        "certification_type": "20x",
                        "certification_path": "Program",
                        "certification_class": "B",
                        "provider_name": "Smoke Provider",
                        "service_name": "Smoke Cloud",
                        "package_id": "FR2400000077",
                    },
                }
            },
        )
        assert r.status_code == 200, r.text
        yield b
    finally:
        delete_doc("authorization_boundaries", b["slug"])


def test_fedramp_vdr_progress_report(authed_page, base_url, boundary):
    page = authed_page
    record_csp(page)
    fedramp = f"{base_url}/authorization_boundaries/{boundary['slug']}/fedramp"
    page.goto(fedramp, wait_until="networkidle")
    card = page.locator("[data-testid='fedramp-progress']")
    gaps = card.locator("[data-testid='fedramp-progress-gaps'] li")
    assert gaps.count() == 1, card.inner_text()
    first_gap = gaps.first.inner_text()
    assert first_gap.startswith("36 VDR/VER rules not answered"), first_gap
    assert card.locator("[data-testid='fedramp-download-progress-json']").count() == 0
    assert_no_csp_violations(page, during="Progress Report card, incomplete")

    assert len(answer_vdr_rules(boundary["slug"])) == 36
    page.goto(fedramp, wait_until="networkidle")
    entry = page.locator(f"[data-testid='fedramp-entry'][data-fedramp-rule='{RULE}']")
    entry.locator("summary").click()
    entry.locator(f"#fedramp_{RULE}_status").select_option("Partially Implemented")
    fields = entry.locator("[data-testid='fedramp-progress-fields']")
    fields.locator(f"#fedramp_{RULE}_progress_cap_status").select_option("In Progress")
    fields.locator(f"#fedramp_{RULE}_progress_cap_target_date").fill("2027-02-01")
    fields.locator(f"#fedramp_{RULE}_progress_cap_confidence").fill("75")
    for key, text in {
        "cap_status_explanation": "Scanner rollout under way.",
        "cap_explanation": "Extend scanning to the third region.",
        "customer_risk": "Low.",
        "provider_compensation": "Manual monthly review.",
        "agency_compensation": "None needed.",
    }.items():
        fields.locator(f"#fedramp_{RULE}_progress_{key}").fill(text)
    entry.locator("[data-testid='fedramp-entry-save']").click()
    page.get_by_text(f"Saved {RULE}.").wait_for(timeout=10000)
    assert_no_csp_violations(page, during="Progress Report plan saved")

    card = page.locator("[data-testid='fedramp-progress']")
    complete = card.locator("[data-testid='fedramp-progress-complete']").inner_text().strip()
    assert complete == "Nothing FedRAMP requires of the report is missing.", card.inner_text()
    release = fedramp_rules_version(boundary["slug"])

    with page.expect_download() as download_info:
        card.locator("[data-testid='fedramp-download-progress-json']").click()
    download = download_info.value
    assert download.suggested_filename == f"{boundary['slug']}-fedramp-vdr-progress-{release}.json"
    with open(download.path(), encoding="utf-8") as f:
        doc = json.load(f)
    assert doc["metadata"]["fedrampId"] == "FR2400000077"
    plan = doc["responses"][RULE]["correctiveActionPlan"]
    assert plan == {
        "capStatus": "In Progress",
        "capStatusExplanation": "Scanner rollout under way.",
        "capTargetDate": "2027-02-01",
        "capExplanation": "Extend scanning to the third region.",
        "capConfidence": 75,
    }, plan

    with page.expect_download() as download_info:
        card.locator("[data-testid='fedramp-download-progress-csv']").click()
    download = download_info.value
    assert download.suggested_filename == f"{boundary['slug']}-fedramp-vdr-progress-{release}.csv"
    with open(download.path(), encoding="utf-8", newline="") as f:
        rows = list(csv.DictReader(f))
    assert [r["ruleId"] for r in rows] == list(doc["responses"])
    row = next(r for r in rows if r["ruleId"] == RULE)
    got = (row["status"], row["capStatus"], row["capConfidence"])
    assert got == ("Partially Implemented", "In Progress", "75"), got
    assert_no_csp_violations(page, during="Progress Report downloads")
