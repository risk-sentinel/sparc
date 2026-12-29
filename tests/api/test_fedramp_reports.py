"""Tests for a boundary's FedRAMP reports (#1354, #1384, #1390).

    /api/v1/authorization_boundaries/:id/fedramp/vulnerability_detail_report
    /api/v1/authorization_boundaries/:id/fedramp/accepted_vulnerability_info
    /api/v1/authorization_boundaries/:id/fedramp/historical_ver_activity
    /api/v1/authorization_boundaries/:id/fedramp/certification_package_overview
    /api/v1/authorization_boundaries/:id/fedramp/progress_report[?format=csv]

The three vulnerability reports name the boundary's FedRAMP Certification
Package Overview address, and a boundary without one is refused with a 422
naming the setting. The overview is written from the boundary's FedRAMP
fields, set through the boundary API, and is refused with a 422 listing what
is missing until they are complete. A complete overview is fed back through
POST /api/v1/document_validations, which must accept it: SPARC's own output
ingests. The VDR/VER migration Progress Report (sparc-8gw) is refused with a
422 listing what is missing until every VDR/VER rule is answered, then served
as JSON and as FedRAMP's CSV. The reports' content, and the 502 when SPARC's own report fails
validation, are covered by the request and service specs
(spec/requests/api/v1/fedramp_reports_spec.rb,
spec/services/fedramp_vulnerability_report_service_spec.rb).

Each test works on a throwaway phase2 boundary, removed afterwards.
"""

# api-inventory: covers fedramp_reports#security_decision_record (exercised in
# test_fedramp_statements.py, which records the answers the record carries)

from __future__ import annotations

import csv
import io
import uuid
from collections.abc import Iterator
from typing import Any

import httpx
import pytest

from conftest import assert_error_envelope, assert_fedramp_file_name

pytestmark = [pytest.mark.exchange, pytest.mark.phase2]

BOUNDARIES = "/api/v1/authorization_boundaries"
REPORTS = ("vulnerability_detail_report", "accepted_vulnerability_info", "historical_ver_activity")
# sparc-k26.1: the name each report is saved under, before its rules release.
FILE_STEMS = {
    "vulnerability_detail_report": "vdr",
    "accepted_vulnerability_info": "avi",
    "historical_ver_activity": "ver-history",
}


@pytest.fixture
def boundary(admin_client: httpx.Client) -> Iterator[dict[str, Any]]:
    response = admin_client.post(
        BOUNDARIES,
        json={
            "authorization_boundary": {
                "name": f"phase2-boundary-fedramp-{uuid.uuid4().hex[:8]}",
                "description": "Created by the FedRAMP report API contract tests (#1354)",
                "fedramp_enabled": True,
            }
        },
    )
    assert response.status_code in (200, 201), response.text
    record = response.json().get("data") or response.json()
    try:
        yield record
    finally:
        admin_client.delete(f"{BOUNDARIES}/{record['id']}")


def _path(boundary: dict[str, Any], report: str) -> str:
    return f"{BOUNDARIES}/{boundary['id']}/fedramp/{report}"


class TestFedrampReports:
    @pytest.mark.validation
    @pytest.mark.parametrize("report", REPORTS)
    def test_boundary_without_package_overview_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any], report: str
    ) -> None:
        response = admin_client.get(_path(boundary, report))
        assert_error_envelope(response, expected_status=422)
        assert "fedramp_package_overview_uri" in response.json()["error"]

    @pytest.mark.validation
    @pytest.mark.parametrize("report", REPORTS)
    def test_unreadable_period_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any], report: str
    ) -> None:
        response = admin_client.get(_path(boundary, report), params={"from": "last week"})
        assert_error_envelope(response, expected_status=422)
        assert "ISO 8601" in response.json()["error"]

    @pytest.mark.happy
    @pytest.mark.parametrize("report", REPORTS)
    def test_report_is_named_with_its_rules_release(
        self, admin_client: httpx.Client, boundary: dict[str, Any], report: str
    ) -> None:
        saved = admin_client.patch(
            f"{BOUNDARIES}/{boundary['id']}",
            json={
                "authorization_boundary": {
                    "fedramp_package_overview_uri": "https://trust.example/cpo.json"
                }
            },
        )
        assert saved.status_code == 200, saved.text
        response = admin_client.get(_path(boundary, report))
        assert response.status_code == 200, response.text
        assert_fedramp_file_name(response, FILE_STEMS[report])

    @pytest.mark.auth
    @pytest.mark.parametrize("report", REPORTS)
    def test_requires_a_token(
        self, anon_client: httpx.Client, boundary: dict[str, Any], report: str
    ) -> None:
        assert_error_envelope(anon_client.get(_path(boundary, report)), expected_status=401)

    @pytest.mark.validation
    @pytest.mark.parametrize("report", REPORTS)
    def test_boundary_without_fedramp_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any], report: str
    ) -> None:
        off = admin_client.patch(
            f"{BOUNDARIES}/{boundary['id']}",
            json={"authorization_boundary": {"fedramp_enabled": False}},
        )
        assert off.status_code == 200, off.text
        response = admin_client.get(_path(boundary, report))
        assert_error_envelope(response, expected_status=422)
        assert "FedRAMP is not enabled" in response.json()["error"]

    @pytest.mark.happy
    def test_exchange_index_lists_no_report_it_cannot_build(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        response = admin_client.get(f"{BOUNDARIES}/{boundary['id']}/exchange_index")
        assert response.status_code == 200, response.text
        formats = [d["format"] for d in response.json()["data"]["documents"]]
        assert "fedramp" not in formats


OVERVIEW = "certification_package_overview"
OVERVIEW_FIELDS = {
    "fedramp_package": {
        "package_id": "FR2400000001",
        "provider_name": "Example Provider",
        "service_name": "Example Cloud",
        "service_acronym": "EXC",
        "service_description": "Created by the FedRAMP report API contract tests (#1390).",
        "certification_type": "20x",
        "certification_path": "Program",
        "certification_class": "B",
        "website": "https://provider.example",
        "logo": "https://provider.example/logo.png",
        "service_types": ["SaaS"],
        "deployment_model": "Public Cloud",
    },
    "fedramp_contacts": [
        {"contact_type": "Security", "name": "Security Team", "email": "security@provider.example"},
        {"contact_type": "Sales", "name": "Sales Team", "phone": "202-555-0123"},
    ],
}


class TestFedrampPackageOverview:
    @pytest.mark.validation
    def test_incomplete_boundary_is_422_listing_what_is_missing(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        response = admin_client.get(_path(boundary, OVERVIEW))
        assert_error_envelope(response, expected_status=422)
        assert "Missing: FedRAMP ID" in response.json()["error"]

    @pytest.mark.happy
    def test_complete_overview_is_served_and_ingests(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        saved = admin_client.patch(
            f"{BOUNDARIES}/{boundary['id']}", json={"authorization_boundary": OVERVIEW_FIELDS}
        )
        assert saved.status_code == 200, saved.text
        assert saved.json()["data"]["fedramp_package"]["service_types"] == ["SaaS"]

        response = admin_client.get(_path(boundary, OVERVIEW))
        assert response.status_code == 200, response.text
        assert_fedramp_file_name(response, "package-overview")  # sparc-k26.1
        overview = response.json()
        assert overview["serviceIdentification"]["fedRampPackageId"] == "FR2400000001"
        # Package overview 0.5.0: the certification path and class beside the type.
        assert overview["serviceIdentification"]["certificationPath"] == "Program"
        assert overview["serviceIdentification"]["certificationClass"] == "B"
        assert {c["contactType"] for c in overview["contactInformation"]} == {"Security", "Sales"}

        checked = admin_client.post(
            "/api/v1/document_validations",
            content=response.content,
            headers={"Content-Type": "application/json"},
        )
        assert checked.status_code == 200, checked.text
        body = checked.json()
        assert body["valid"] is True, body["errors"]
        assert body["document_type"] == "certification-package-overview"

        index = admin_client.get(f"{BOUNDARIES}/{boundary['id']}/exchange_index")
        documents = index.json()["data"]["documents"]
        types = [d["document_type"] for d in documents if d["format"] == "fedramp"]
        assert types == ["certification-package-overview"]

    @pytest.mark.validation
    def test_value_the_schema_does_not_allow_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        response = admin_client.patch(
            f"{BOUNDARIES}/{boundary['id']}",
            json={"authorization_boundary": {"fedramp_package": {"certification_type": "Rev4"}}},
        )
        assert response.status_code == 422, response.text
        assert "Certification type must be one of" in response.text

    @pytest.mark.auth
    def test_requires_a_token(self, anon_client: httpx.Client, boundary: dict[str, Any]) -> None:
        assert_error_envelope(anon_client.get(_path(boundary, OVERVIEW)), expected_status=401)


# sparc-8gw: FedRAMP's VDR/VER migration Progress Report (Mini-SDR).
PROGRESS = "progress_report"
PROGRESS_PACKAGE = {
    "certification_type": "20x",
    "certification_path": "Program",
    "certification_class": "B",
    "provider_name": "Phase2 Provider",
    "service_name": "Phase2 Cloud",
    "package_id": "FR2400000099",
}


@pytest.fixture
def progress_boundary(admin_client: httpx.Client) -> Iterator[dict[str, Any]]:
    response = admin_client.post(
        BOUNDARIES,
        json={
            "authorization_boundary": {
                "name": f"phase2-boundary-fedramp-progress-{uuid.uuid4().hex[:8]}",
                "description": "Created by the FedRAMP Progress Report API tests (sparc-8gw)",
                "fedramp_enabled": True,
                "fedramp_package": PROGRESS_PACKAGE,
            }
        },
    )
    assert response.status_code in (200, 201), response.text
    record = response.json().get("data") or response.json()
    try:
        yield record
    finally:
        admin_client.delete(f"{BOUNDARIES}/{record['id']}")


def _vdr_rule_ids(client: httpx.Client, boundary: dict[str, Any]) -> list[str]:
    listed = client.get(f"{BOUNDARIES}/{boundary['id']}/fedramp_statements", params={"kind": "frr"})
    assert listed.status_code == 200, listed.text
    return [r["rule_id"] for r in listed.json()["data"] if r["rule_id"][:4] in ("VDR-", "VER-")]


def _answer(
    client: httpx.Client, boundary: dict[str, Any], rule_id: str, **fields: Any
) -> httpx.Response:
    return client.put(
        f"{BOUNDARIES}/{boundary['id']}/fedramp_statements/frr/{rule_id}",
        json={"fedramp_statement": fields},
    )


class TestFedrampProgressReport:
    @pytest.mark.validation
    def test_incomplete_report_is_422_listing_what_is_missing(
        self, admin_client: httpx.Client, progress_boundary: dict[str, Any]
    ) -> None:
        response = admin_client.get(_path(progress_boundary, PROGRESS))
        assert_error_envelope(response, expected_status=422)
        first_gap = response.json()["details"][0]
        assert first_gap.startswith("36 VDR/VER rules not answered: VDR-CSO-DET"), first_gap

    @pytest.mark.happy
    def test_answered_report_is_served_as_json_and_csv(
        self, admin_client: httpx.Client, progress_boundary: dict[str, Any]
    ) -> None:
        ids = _vdr_rule_ids(admin_client, progress_boundary)
        assert len(ids) == 36  # every VDR/VER rule but the Rev5 one (VDR-TFR-MVF)
        assert "VDR-TFR-MVF" not in ids
        for rule_id in ids:
            saved = _answer(
                admin_client, progress_boundary, rule_id,
                status="Implemented", implementation=f"How {rule_id} is met.",
            )
            assert saved.status_code == 201, saved.text

        response = admin_client.get(_path(progress_boundary, PROGRESS))
        assert response.status_code == 200, response.text
        doc = response.json()
        assert doc["metadata"]["schemaVersion"] == "0.2.0"
        assert doc["metadata"]["fedrampId"] == "FR2400000099"
        assert (doc["metadata"]["framework"], doc["metadata"]["class"]) == ("20x", "B")
        assert len(doc["responses"]) == 37
        assert doc["responses"]["VDR-TFR-MVF"]["status"] == "Not Applicable"
        assert doc["responses"]["VDR-CSO-DET"]["status"] == "Fully Implemented"
        assert response.headers["X-SPARC-Progress-To-Review"] == "0"
        disposition = response.headers["Content-Disposition"]
        assert f'-fedramp-vdr-progress-{doc["metadata"]["rulesVersion"]}.json"' in disposition

        as_csv = admin_client.get(_path(progress_boundary, PROGRESS), params={"format": "csv"})
        assert as_csv.status_code == 200, as_csv.text
        assert as_csv.headers["Content-Type"].startswith("text/csv")
        rows = list(csv.DictReader(io.StringIO(as_csv.text)))
        assert [r["ruleId"] for r in rows] == list(doc["responses"])
        assert {r["fedrampId"] for r in rows} == {"FR2400000099"}

    @pytest.mark.validation
    def test_not_applicable_on_a_mandatory_rule_is_422(
        self, admin_client: httpx.Client, progress_boundary: dict[str, Any]
    ) -> None:
        response = _answer(
            admin_client, progress_boundary, "VDR-CSO-DET", progress_report={"not_applicable": True}
        )
        assert_error_envelope(response, expected_status=422)
        assert "VDR-CSO-DET can never be Not Applicable" in response.json()["error"]

    @pytest.mark.validation
    def test_unknown_format_is_422(
        self, admin_client: httpx.Client, progress_boundary: dict[str, Any]
    ) -> None:
        response = admin_client.get(_path(progress_boundary, PROGRESS), params={"format": "xml"})
        assert_error_envelope(response, expected_status=422)

    @pytest.mark.auth
    def test_progress_report_requires_a_token(
        self, anon_client: httpx.Client, progress_boundary: dict[str, Any]
    ) -> None:
        response = anon_client.get(_path(progress_boundary, PROGRESS))
        assert_error_envelope(response, expected_status=401)
