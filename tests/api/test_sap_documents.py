"""Tests for /api/v1/sap_documents.

5 logical endpoints — CRUD + export. Same shape as SSP without convert
or update_fields. See test_ssp_documents.py for the reference
implementation.
"""

# api-inventory: covers sap_documents#export_signature
#   (verified in test_export_signatures_1423.py, with an independent Ed25519 verifier)

# Coverage declared for bin/api_inventory_check.rb. These endpoints are
# exercised through shared contract mixins, which express an endpoint as a
# URL path rather than by action name, so the inventory's string match
# cannot see them.
# api-inventory: covers sap_documents#import_fields_preview
# api-inventory: covers sap_documents#import_fields_confirm
# api-inventory: covers sap_documents#export
# api-inventory: covers sap_documents#import

from __future__ import annotations

import uuid
from collections.abc import Iterator
from typing import Any

import httpx
import pytest

from _crud_contract import CrudContract
from _document_helpers import create_doc, delete_doc, make_payload
from _field_import_contract import FieldImportContract
from _oscal_export_contract import OscalExportContract
from conftest import assert_error_envelope, assert_paginated_envelope
from schemas import (
    SapDocumentIndex,
    SapDocumentShow,
    assert_create_round_trip,
    assert_update_round_trip,
    validate_index_response,
    validate_show_response,
)

pytestmark = [pytest.mark.documents, pytest.mark.phase1]


PATH = "/api/v1/sap_documents"
PARAM_KEY = "sap_document"


def _new_payload(boundary_id: int) -> dict[str, Any]:
    # #952 — an assessment plan plans the assessment of ONE system, so the
    # boundary is required at create. Mirrors test_sar_documents.py.
    return make_payload(PARAM_KEY, {"authorization_boundary_id": boundary_id})


@pytest.fixture
def sap_doc(admin_client: httpx.Client, seeded_boundary_id: int) -> Iterator[dict[str, Any]]:
    doc = create_doc(admin_client, PATH, _new_payload(seeded_boundary_id))
    try:
        yield doc
    finally:
        delete_doc(admin_client, PATH, doc["slug"])


# #995 — the shared matrix for this group: documented status, an INDEPENDENT
# read after every write, gone-from-show-and-index after delete, and a refused
# caller changing nothing.
# #995 — the shared field-import contract.
class TestFieldImportContract(FieldImportContract):
    PATH = PATH

    def _document_slug(self, admin_client):
        if getattr(self, "_imp_slug", None):
            return self._imp_slug
        docs = admin_client.get(PATH, params={"items": 20}).json()["data"]
        for row in docs:
            export = admin_client.get(f"{PATH}/{row['slug']}/export")
            if export.status_code != 200:
                continue
            controls = export.json().get("controls") or []
            if controls:
                self._imp_slug = row["slug"]
                self._imp_control = controls[0]
                self._imp_uuid = controls[0]["uuid"]
                return self._imp_slug

        # No seeded SAP carries controls, so build one rather than skip: #844's
        # `generate` produces a POPULATED plan from an SSP. A field-import
        # contract that quietly skips because the instance happens to hold no
        # suitable document tests nothing at all.
        ssps = admin_client.get("/api/v1/ssp_documents", params={"items": 20}).json()["data"]
        for ssp in ssps:
            generated = admin_client.post(
                f"{PATH}/generate",
                json={"sap_document": {"ssp_document_id": ssp["slug"]}},
            )
            if generated.status_code not in (200, 201):
                continue
            slug = generated.json()["data"]["slug"]
            export = admin_client.get(f"{PATH}/{slug}/export")
            controls = export.json().get("controls") or []
            if controls:
                self._imp_slug = slug
                self._imp_control = controls[0]
                self._imp_uuid = controls[0]["uuid"]
                return self._imp_slug

        raise AssertionError(
            "no SAP has controls and none could be generated from an SSP — the "
            "field-import contract cannot run without a populated document"
        )

    def _target(self, admin_client):
        self._document_slug(admin_client)
        # This type keys directly on NIST controls and has no duplicates, so the
        # `control_id` is a valid address — which is the common path worth
        # covering here. CDEF exercises uuid addressing (#1028).
        return {
            "uuid": self._imp_uuid,
            "key": self._imp_control["control_id"],
            "field": "notes",
        }


class TestCrudContract(CrudContract):
    PATH = PATH
    PARAM_KEY = PARAM_KEY
    IDENTIFIER = "slug"

    def _payload(self, admin_client):
        boundaries = admin_client.get("/api/v1/authorization_boundaries", params={"items": 1})
        rows = boundaries.json()["data"]
        assert rows, "no authorization boundary on this instance"
        return _new_payload(rows[0]["id"])[PARAM_KEY]


class TestIndex:
    @pytest.mark.happy
    def test_admin_lists_documents(self, admin_client: httpx.Client) -> None:
        response = admin_client.get(PATH)
        assert response.status_code == 200, response.text
        assert_paginated_envelope(response.json())
        # #433 slice 2 — content-style validation
        validate_index_response(response, SapDocumentIndex)

    @pytest.mark.pagination
    def test_pagination_query_params_respected(self, admin_client: httpx.Client) -> None:
        response = admin_client.get(PATH, params={"page": 1, "items": 5})
        assert response.status_code == 200
        meta = response.json()["meta"]
        assert meta["page"] == 1 and meta["items"] == 5

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(anon_client.get(PATH), expected_status=401)


class TestShow:
    @pytest.mark.happy
    def test_admin_shows_document(
        self, admin_client: httpx.Client, sap_doc: dict[str, Any]
    ) -> None:
        response = admin_client.get(f"{PATH}/{sap_doc['slug']}")
        # #433 slice 2 — content-style validation (detailed Show shape)
        envelope = validate_show_response(response, SapDocumentShow)
        assert envelope.data.slug == sap_doc["slug"]

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(anon_client.get(f"{PATH}/anything"), expected_status=401)

    def test_unknown_slug_returns_404(self, admin_client: httpx.Client) -> None:
        response = admin_client.get(f"{PATH}/missing-{uuid.uuid4().hex}")
        assert_error_envelope(response, expected_status=404)


class TestCreate:
    @pytest.mark.happy
    def test_admin_creates_document(

        self, admin_client: httpx.Client, seeded_boundary_id: int

    ) -> None:
        response = admin_client.post(PATH, json=_new_payload(seeded_boundary_id))
        assert response.status_code in (200, 201), response.text
        delete_doc(admin_client, PATH, response.json()["data"]["slug"])

    @pytest.mark.happy
    def test_create_round_trip(

        self, admin_client: httpx.Client, seeded_boundary_id: int

    ) -> None:
        """#433 slice 3 — fields sent on Create must come back from Show."""
        assert_create_round_trip(
            admin_client, PATH, _new_payload(seeded_boundary_id), PARAM_KEY, SapDocumentShow
        )

    @pytest.mark.auth
    def test_no_token_returns_401(

        self, anon_client: httpx.Client, seeded_boundary_id: int

    ) -> None:
        assert_error_envelope(
            anon_client.post(PATH, json=_new_payload(seeded_boundary_id)), expected_status=401
        )

    @pytest.mark.authz
    def test_non_admin_without_write_returns_403(

        self, user_client: httpx.Client, seeded_boundary_id: int

    ) -> None:
        response = user_client.post(PATH, json=_new_payload(seeded_boundary_id))
        assert response.status_code in (401, 403)

    @pytest.mark.validation
    def test_missing_name_returns_422(self, admin_client: httpx.Client) -> None:
        response = admin_client.post(PATH, json={PARAM_KEY: {"description": "no name"}})
        assert_error_envelope(response, expected_status=422)


class TestUpdate:
    @pytest.mark.happy
    def test_admin_updates_via_put(
        self, admin_client: httpx.Client, sap_doc: dict[str, Any]
    ) -> None:
        new_desc = f"updated {uuid.uuid4().hex[:6]}"
        response = admin_client.put(
            f"{PATH}/{sap_doc['slug']}",
            json={PARAM_KEY: {"description": new_desc}},
        )
        assert response.status_code == 200, response.text
        assert response.json()["data"]["description"] == new_desc

    @pytest.mark.happy
    def test_admin_updates_via_patch(
        self, admin_client: httpx.Client, sap_doc: dict[str, Any]
    ) -> None:
        """The PATCH persists, confirmed by an independent read.

        This asserted only a status code until #995 — it would have passed
        against an endpoint that discarded the payload entirely, which is
        exactly what #994 did.
        """
        assert_update_round_trip(
            admin_client,
            PATH,
            sap_doc["slug"],
            {"description": f"patched {uuid.uuid4().hex[:6]}"},
            PARAM_KEY,
            SapDocumentShow,
            restore=False,  # the fixture owns this document and deletes it
        )

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(
            anon_client.put(f"{PATH}/anything", json={}), expected_status=401
        )


class TestDestroy:
    @pytest.mark.happy
    def test_admin_destroys_document(

        self, admin_client: httpx.Client, seeded_boundary_id: int

    ) -> None:
        doc = create_doc(admin_client, PATH, _new_payload(seeded_boundary_id))
        response = admin_client.delete(f"{PATH}/{doc['slug']}")
        assert response.status_code == 200
        assert response.json()["data"]["deleted"] is True

    @pytest.mark.auth
    def test_no_token_returns_401(self, anon_client: httpx.Client) -> None:
        assert_error_envelope(anon_client.delete(f"{PATH}/anything"), expected_status=401)


# #1181 — the OSCAL formats of `export`, through the shared contract.
class TestOscalExportContract(OscalExportContract):
    PATH = PATH
    ROOT_KEY = "assessment-plan"
