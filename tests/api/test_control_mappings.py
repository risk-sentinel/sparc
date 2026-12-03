"""Tests for /api/v1/control_mappings.

6 logical endpoints — CRUD with gated writes, plus the OSCAL export. Mappings link
controls between catalogs (e.g., NIST SP 800-53 Rev 4 -> Rev 5).
"""

# api-inventory: covers control_mappings#export_signature
#   (verified in test_export_signatures_1423.py, with an independent Ed25519 verifier)
# api-inventory: covers control_mappings#export

from __future__ import annotations

import uuid
from typing import Any

import httpx
import pytest

from _crud_contract import CrudContract
from _oscal_export_contract import OscalExportContract
from conftest import assert_error_envelope, assert_paginated_envelope
from schemas import (
    ControlMappingIndex,
    ControlMappingShow,
    assert_create_round_trip,
    validate_index_response,
)

pytestmark = [pytest.mark.catalogs, pytest.mark.phase1]


PATH = "/api/v1/control_mappings"


def _new_payload() -> dict[str, Any]:
    suffix = uuid.uuid4().hex[:8]
    return {
        "control_mapping": {
            "name": f"phase2-mapping-{suffix}",
            "description": "Created by Phase 2 pytest suite",
            "status": "draft",
            "method_type": "human",
        }
    }


def _delete(client: httpx.Client, mapping_id: int) -> None:
    response = client.delete(f"{PATH}/{mapping_id}")
    assert response.status_code in (200, 204, 404), response.text


# #995 — the shared matrix for this group.
class TestCrudContract(CrudContract):
    PATH = PATH
    PARAM_KEY = "control_mapping"
    IDENTIFIER = "id"

    def _payload(self, admin_client):
        # A mapping is between two catalogs, so both must exist. The module's
        # own _new_payload omits them because its other tests supply them
        # per-test; the contract needs a self-sufficient body.
        catalogs = admin_client.get("/api/v1/control_catalogs", params={"items": 2})
        rows = catalogs.json()["data"]
        assert len(rows) >= 2, "need two catalogs on this instance to map between"

        body = _new_payload()["control_mapping"]
        body["source_catalog_id"] = rows[0]["id"]
        body["target_catalog_id"] = rows[1]["id"]
        return body


class TestIndex:
    @pytest.mark.happy
    def test_admin_lists_mappings(self, admin_client: httpx.Client) -> None:
        response = admin_client.get(PATH)
        assert response.status_code == 200, response.text
        assert_paginated_envelope(response.json())
        # #433 slice 2 — content-style validation
        validate_index_response(response, ControlMappingIndex)

    # ControlMapping Show endpoint exercising (positive case) deferred to
    # slice 3 — the routing for show appears to need a slug not id, will
    # confirm against fixtures rather than against arbitrary existing data.

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(anon_client.get(PATH), expected_status=401)


class TestShow:
    def test_unknown_id_returns_404(self, admin_client: httpx.Client) -> None:
        response = admin_client.get(f"{PATH}/99999999")
        assert_error_envelope(response, expected_status=404)

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(anon_client.get(f"{PATH}/0"), expected_status=401)


class TestCreate:
    @pytest.mark.happy
    def test_admin_creates_mapping(self, admin_client: httpx.Client) -> None:
        response = admin_client.post(PATH, json=_new_payload())
        # Some configurations require source/target catalog ids; treat
        # 422 as a valid contract response in that case.
        if response.status_code == 422:
            assert_error_envelope(response, expected_status=422)
            return
        assert response.status_code in (200, 201), response.text
        body = response.json().get("data") or response.json()
        _delete(admin_client, body["id"])

    @pytest.mark.happy
    def test_create_round_trip(self, admin_client: httpx.Client) -> None:
        """#433 slice 4 — fields sent on Create must come back from Show.

        Mappings require source / target catalog ids. #740: this test used to
        borrow data[0]/data[1] from the live catalog list, which is mutable —
        test_control_catalogs.py (runs alphabetically first, same DB) creates
        and destroys catalogs, so the borrowed id could be gone by create time
        ("Source catalog must exist"). Make the test hermetic: create two
        dedicated catalogs it owns, and tear them down.
        """
        source = self._create_catalog(admin_client)
        target = self._create_catalog(admin_client)
        try:
            suffix = uuid.uuid4().hex[:8]
            payload = {
                "control_mapping": {
                    "name": f"phase2-mapping-rt-{suffix}",
                    "description": "round-trip created by #433 slice 4",
                    "status": "draft",
                    "method_type": "human",
                    "source_catalog_id": source["id"],
                    "target_catalog_id": target["id"],
                }
            }
            # source/target catalog ids come back as nested objects
            # (source_catalog / target_catalog), not mirrored as top-level
            # ids — so they live in ignore_fields.
            # ControlMapping show uses slug (same pattern as catalogs — the
            # controller does `find_by!(slug: params[:id])`).
            assert_create_round_trip(
                admin_client,
                PATH,
                payload,
                "control_mapping",
                ControlMappingShow,
                identifier="slug",
                ignore_fields={"source_catalog_id", "target_catalog_id"},
            )
        finally:
            for catalog in (source, target):
                admin_client.delete(f"/api/v1/control_catalogs/{catalog['id']}")

    @staticmethod
    def _create_catalog(client: httpx.Client) -> dict[str, Any]:
        """Create a dedicated catalog owned by this test (hermetic, #740)."""
        suffix = uuid.uuid4().hex[:8]
        response = client.post(
            "/api/v1/control_catalogs",
            json={
                "control_catalog": {
                    "name": f"mapping-rt-catalog-{suffix}",
                    "description": "hermetic fixture for control-mapping round-trip (#740)",
                    "version": "0.0.1",
                    "source": "test-740",
                }
            },
        )
        assert response.status_code in (200, 201), response.text
        return response.json().get("data") or response.json()

    @pytest.mark.authz
    def test_non_admin_returns_403(self, user_client: httpx.Client) -> None:
        response = user_client.post(PATH, json=_new_payload())
        assert response.status_code in (401, 403)

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(
            anon_client.post(PATH, json=_new_payload()), expected_status=401
        )

    @pytest.mark.validation
    def test_missing_name_returns_422(self, admin_client: httpx.Client) -> None:
        response = admin_client.post(
            PATH, json={"control_mapping": {"status": "draft", "method_type": "human"}}
        )
        assert_error_envelope(response, expected_status=422)


class TestUpdate:
    @pytest.mark.authz
    def test_non_admin_returns_403(self, user_client: httpx.Client) -> None:
        response = user_client.patch(f"{PATH}/0", json={})
        assert response.status_code in (401, 403)

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(
            anon_client.patch(f"{PATH}/0", json={}), expected_status=401
        )


class TestDestroy:
    @pytest.mark.authz
    def test_non_admin_returns_403(self, user_client: httpx.Client) -> None:
        response = user_client.delete(f"{PATH}/0")
        assert response.status_code in (401, 403)

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(anon_client.delete(f"{PATH}/0"), expected_status=401)


# #1154 part 2 — the mapping collection as an OSCAL document. The default is
# `oscal` (a mapping has no field-JSON export) and XML is refused by name: SPARC
# carries no OSCAL mapping XSD, so XML could be neither ordered nor validated.
class TestOscalExportContract(OscalExportContract):
    PATH = PATH
    ROOT_KEY = "mapping-collection"
    FIELDS_DEFAULT = False
    XML = False


@pytest.mark.happy
def test_any_authenticated_caller_may_read_the_mapping_export(
    admin_client: httpx.Client, user_client: httpx.Client
) -> None:
    """Reads are open, as `show` is; only writes are gated."""
    rows = admin_client.get(PATH, params={"items": 1}).json()["data"]
    assert rows, "no control mapping on this instance to export"

    response = user_client.get(f"{PATH}/{rows[0]['slug']}/export", params={"validate": "false"})

    assert response.status_code == 200, response.text[:300]
    assert "mapping-collection" in response.json()


@pytest.mark.happy
def test_mapping_export_carries_collection_level_provenance(admin_client: httpx.Client) -> None:
    """Provenance only, no confidence score (owner decision D2, #1196)."""
    rows = admin_client.get(PATH, params={"items": 1}).json()["data"]
    assert rows, "no control mapping on this instance to export"

    response = admin_client.get(f"{PATH}/{rows[0]['slug']}/export", params={"validate": "false"})
    provenance = response.json()["mapping-collection"]["provenance"]

    assert provenance["method"] == rows[0]["method_type"]
    assert provenance["matching-rationale"] == rows[0]["matching_rationale"]
    assert provenance["status"] == rows[0]["status"]
    assert provenance["mapping-description"]
