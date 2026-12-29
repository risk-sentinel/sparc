"""Tests for a boundary's FedRAMP statements (#1390).

    GET /api/v1/authorization_boundaries/:id/fedramp_statements[?kind=frr|ksi]
    GET /api/v1/authorization_boundaries/:id/fedramp_statements/:kind/:rule_id
    PUT /api/v1/authorization_boundaries/:id/fedramp_statements/:kind/:rule_id

The boundary's answer to each FedRAMP rule that applies to its certification
profile, and to each Key Security Indicator: what its Security Decision
Record carries; the record itself
(GET /api/v1/authorization_boundaries/:id/fedramp/security_decision_record) is
fed back through POST /api/v1/document_validations, which must accept it.
Each test works on a throwaway phase2 boundary with FedRAMP on, a 20x Program
Class B profile and an overview address, removed afterwards.
"""

from __future__ import annotations

import uuid
from collections.abc import Iterator
from typing import Any

import httpx
import pytest

from conftest import assert_error_envelope, assert_fedramp_file_name, assert_rules_release

pytestmark = [pytest.mark.exchange, pytest.mark.phase2]

BOUNDARIES = "/api/v1/authorization_boundaries"
PROFILE = {"certification_type": "20x", "certification_path": "Program", "certification_class": "B"}


@pytest.fixture
def boundary(admin_client: httpx.Client) -> Iterator[dict[str, Any]]:
    response = admin_client.post(
        BOUNDARIES,
        json={
            "authorization_boundary": {
                "name": f"phase2-boundary-fedramp-sdr-{uuid.uuid4().hex[:8]}",
                "description": "Created by the FedRAMP statement API contract tests (#1390)",
                "fedramp_enabled": True,
                "fedramp_package": PROFILE,
                "fedramp_package_overview_uri": "https://provider.example/cpo.json",
            }
        },
    )
    assert response.status_code in (200, 201), response.text
    record = response.json().get("data") or response.json()
    try:
        yield record
    finally:
        admin_client.delete(f"{BOUNDARIES}/{record['id']}")


def _path(boundary: dict[str, Any], tail: str = "") -> str:
    return f"{BOUNDARIES}/{boundary['id']}/fedramp_statements{tail}"


class TestFedrampStatements:
    @pytest.mark.happy
    def test_lists_rules_for_the_profile(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        response = admin_client.get(_path(boundary))
        assert response.status_code == 200, response.text
        body = response.json()
        assert body["meta"]["certification_class"] == "B"
        ids = {r["rule_id"] for r in body["data"]}
        assert "SDR-CSO-FRR" in ids
        assert "FRC-CSF-BSL" not in ids  # Rev5 only
        # sparc-2ud: the release is named as FedRAMP names it, and answers to
        # rules that no longer apply are reported apart (never in `data`).
        assert body["meta"]["rules_version"] == "CR26.v33"
        assert isinstance(body["orphaned"], list)
        assert body["meta"]["orphaned"] == len(body["orphaned"])
        assert not ids & {o["rule_id"] for o in body["orphaned"]}

    @pytest.mark.happy
    def test_each_ksi_carries_its_force_for_the_boundary_class(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        # sparc-8rw: CR26.v33 makes six KSIs optional (MAY) for 20x Class B.
        response = admin_client.get(_path(boundary), params={"kind": "ksi"})
        assert response.status_code == 200, response.text
        forces = {r["rule_id"]: r["force"] for r in response.json()["data"]}
        assert len(forces) == 46
        assert {k for k, f in forces.items() if f == "MAY"} == {
            "KSI-CNA-EIS", "KSI-MLA-ALA", "KSI-MLA-EVC",
            "KSI-SVC-PRR", "KSI-SVC-RUD", "KSI-SVC-VCM",
        }
        assert {f for k, f in forces.items() if f != "MAY"} == {"MUST"}
        one = admin_client.get(_path(boundary, "/ksi/KSI-SVC-VCM"))
        assert one.status_code == 200, one.text
        assert one.json()["data"]["force"] == "MAY"

    @pytest.mark.happy
    def test_records_and_reads_back_a_statement(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        path = _path(boundary, "/ksi/KSI-CED-RAT")
        first = admin_client.put(
            path,
            json={"fedramp_statement": {"status": "Implemented", "tests": ["quarterly review"]}},
        )
        assert first.status_code == 201, first.text
        again = admin_client.put(path, json={"fedramp_statement": {"implementation": "Reviewed."}})
        assert again.status_code == 200, again.text
        answer = admin_client.get(path).json()["data"]["answer"]
        assert answer["status"] == "Implemented"
        assert answer["tests"] == ["quarterly review"]
        assert answer["implementation"] == "Reviewed."

    @pytest.mark.validation
    def test_rule_outside_the_profile_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        response = admin_client.put(
            _path(boundary, "/frr/FRC-CSF-BSL"),
            json={"fedramp_statement": {"status": "Implemented"}},
        )
        assert_error_envelope(response, expected_status=422)
        assert "does not apply" in response.json()["error"]

    @pytest.mark.validation
    def test_status_outside_the_schema_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        response = admin_client.put(
            _path(boundary, "/frr/SDR-CSO-FRR"), json={"fedramp_statement": {"status": "Done"}}
        )
        assert_error_envelope(response, expected_status=422)

    @pytest.mark.validation
    def test_client_sent_rules_version_is_422(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        # sparc-k26.1: SPARC sets the release an answer is given under.
        response = admin_client.put(
            _path(boundary, "/frr/SDR-CSO-FRR"),
            json={"fedramp_statement": {"status": "Implemented", "rules_version": "CR99.v01"}},
        )
        assert_error_envelope(response, expected_status=422)
        assert "rules_version" in response.text

    @pytest.mark.auth
    def test_requires_a_token(self, anon_client: httpx.Client, boundary: dict[str, Any]) -> None:
        assert_error_envelope(anon_client.get(_path(boundary)), expected_status=401)

    @pytest.mark.happy
    def test_security_decision_record_carries_the_answer_and_ingests(
        self, admin_client: httpx.Client, boundary: dict[str, Any]
    ) -> None:
        saved = admin_client.put(
            _path(boundary, "/frr/SDR-CSO-FRR"),
            json={
                "fedramp_statement": {"status": "Implemented", "implementation": "SPARC writes it."}
            },
        )
        assert saved.status_code == 201, saved.text
        # sparc-k26.1: the answer names the release it was given under.
        release = assert_rules_release(saved.json()["data"]["answer"]["rules_version"])
        response = admin_client.get(
            f"{BOUNDARIES}/{boundary['id']}/fedramp/security_decision_record"
        )
        assert response.status_code == 200, response.text
        record = response.json()
        assert record["fedRampRequirements"][0]["frrID"] == "SDR-CSO-FRR"
        assert int(response.headers["X-SPARC-SDR-Gaps"]) > 0
        # Every answer was given under the release in force: nothing to review.
        assert response.headers["X-SPARC-SDR-To-Review"] == "0"
        assert_fedramp_file_name(response, "sdr", release)
        checked = admin_client.post(
            "/api/v1/document_validations",
            content=response.content,
            headers={"Content-Type": "application/json"},
        )
        assert checked.status_code == 200, checked.text
        assert checked.json()["valid"] is True, checked.json()["errors"]
        assert checked.json()["document_type"] == "security-decision-record"
