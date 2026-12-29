"""Shared pytest fixtures for the SPARC API test suite (issue #413 Phase 2).

Fixtures fall into three groups:

1. **Configuration** — read from env vars at session start. Fail fast with a
   clear message if any required value is missing, so CI / local runs do not
   silently produce confusing 401 / connection errors.

2. **HTTP clients** — pre-authenticated httpx clients for each role:
   ``admin_client``, ``user_client``, ``anon_client``. Tests use whichever
   role they are exercising; the auth-failure tests use ``anon_client`` or
   build their own client with a deliberately bad token.

3. **Test data helpers** — factories that build minimum-viable request
   bodies for create / update operations. Each test module can override
   them locally if it needs a more specific shape.

The suite expects a running SPARC instance, identified by
``SPARC_TEST_BASE_URL``. Tests are written to be safe against shared state:
each module that creates resources cleans up after itself in a fixture
teardown step. Tests that read existing data (catalogs, KSI indicators)
treat what they find as an opaque list and assert on shape, not content.
"""

from __future__ import annotations

import os
import re
import time
from collections.abc import Iterator
from typing import Any

import httpx
import pytest
from dotenv import load_dotenv

# Load .env from the tests/api/ directory at import time. Lets developers
# keep their local tokens in tests/api/.env (which is gitignored) without
# having to source it manually before each pytest run.
load_dotenv()


# ── Configuration fixtures ────────────────────────────────────────────────

def _required_env(key: str) -> str:
    value = os.environ.get(key)
    if not value:
        pytest.exit(
            f"Missing required env var {key}. "
            f"See tests/api/README.md for the full list. "
            f"Local default location: tests/api/.env",
            returncode=2,
        )
    return value


@pytest.fixture(scope="session")
def base_url() -> str:
    """Root URL of the SPARC instance under test, no trailing slash."""
    return _required_env("SPARC_TEST_BASE_URL").rstrip("/")


@pytest.fixture(scope="session")
def admin_token() -> str:
    """Bearer token for a user with the admin role."""
    return _required_env("SPARC_TEST_ADMIN_TOKEN")


@pytest.fixture(scope="session")
def user_token() -> str:
    """Bearer token for a non-admin user with read-level permissions only.

    Tests use this to assert that authorization gates reject privilege
    escalation attempts (e.g. a non-admin POSTing to ``/users``).
    """
    return _required_env("SPARC_TEST_USER_TOKEN")


# ── HTTP client fixtures ──────────────────────────────────────────────────

def _build_client(base_url: str, token: str | None = None) -> httpx.Client:
    headers = {"Accept": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    # SPARC_TEST_INSECURE_TLS=1 disables cert verification, for running against a
    # prod-parity local stack behind a self-signed TLS proxy (docker-compose.ubi9
    # + caddy on https://localhost:3443). Mirrors the ui-smoke suite's
    # SPARC_SMOKE_INSECURE_TLS. Never set against a real deployment.
    verify = os.environ.get("SPARC_TEST_INSECURE_TLS") != "1"
    return httpx.Client(
        base_url=base_url,
        headers=headers,
        timeout=httpx.Timeout(connect=5.0, read=30.0, write=10.0, pool=5.0),
        follow_redirects=False,
        verify=verify,
    )


@pytest.fixture(scope="session")
def admin_client(base_url: str, admin_token: str) -> Iterator[httpx.Client]:
    with _build_client(base_url, admin_token) as client:
        yield client


@pytest.fixture(scope="session")
def user_client(base_url: str, user_token: str) -> Iterator[httpx.Client]:
    with _build_client(base_url, user_token) as client:
        yield client


@pytest.fixture(scope="session")
def anon_client(base_url: str) -> Iterator[httpx.Client]:
    """Client with no Authorization header. Use for 401 coverage."""
    with _build_client(base_url, token=None) as client:
        yield client


@pytest.fixture(scope="session")
def bad_token_client(base_url: str) -> Iterator[httpx.Client]:
    """Client with a syntactically valid but unrecognized Bearer token.

    Distinct from ``anon_client`` because some controllers distinguish
    "no token" from "wrong token" — both should return 401, and the
    distinction lets tests assert that.
    """
    with _build_client(base_url, token="sparc_invalid_token_for_test") as client:
        yield client


# ── Rate-limit pacing (#758) ──────────────────────────────────────────────

# POST /api/v1/sessions/from_token is rate-limited per IP. A full-suite run can
# saturate the bucket before the auth-contract assertions run, turning a real
# 204/401 into a 429 (which the tests used to skip). Wait out the throttle —
# honoring Retry-After — so the contract is actually verified. This paces the
# TEST client only; it does not touch the server's rate-limit protection.
def post_from_token(client: httpx.Client, path: str = "/api/v1/sessions/from_token",
                    *, max_attempts: int = 6, cap_seconds: float = 10.0) -> httpx.Response:
    delay = 1.0
    response = client.post(path)
    attempts = 1
    while response.status_code == 429 and attempts < max_attempts:
        retry_after = response.headers.get("retry-after", "")
        wait = float(retry_after) if retry_after.isdigit() else delay
        time.sleep(min(wait, cap_seconds))
        delay = min(delay * 2, cap_seconds)
        response = client.post(path)
        attempts += 1
    return response


# ── Content provisioning helper (#757) ────────────────────────────────────

# Slug/id of any published profile on the instance, else None. Content-gated
# review fixtures (CDEF) source real controls by populating from a published
# profile — the seeded resolved baseline — so the submit -> approve/reject
# contract runs instead of skipping.
def published_profile(client: httpx.Client) -> Any | None:
    resp = client.get("/api/v1/profile_documents", params={"items": 100})
    if resp.status_code != 200:
        return None
    for item in resp.json().get("data", []):
        if (item.get("lifecycle_status") or item.get("status")) == "published":
            return item.get("slug") or item.get("id")
    return None


# ── Smoke test the instance is reachable ─────────────────────────────────

@pytest.fixture(scope="session", autouse=True)
def _instance_is_alive(admin_client: httpx.Client) -> None:
    """Fail fast at session start if the instance is unreachable.

    Saves ~30s per run when the SPARC service is down — tests would
    otherwise each timeout individually with confusing connection errors.
    """
    try:
        response = admin_client.get("/api/v1/available")
    except httpx.HTTPError as exc:
        pytest.exit(
            f"SPARC instance unreachable at {admin_client.base_url}: {exc}. "
            f"Verify SPARC_TEST_BASE_URL points at a running instance.",
            returncode=2,
        )
    if response.status_code == 401:
        pytest.exit(
            "SPARC_TEST_ADMIN_TOKEN was rejected by /api/v1/available "
            "(401). Verify the token is current and has not been revoked.",
            returncode=2,
        )
    if not response.is_success:
        pytest.exit(
            f"Smoke check against /api/v1/available returned "
            f"{response.status_code}: {response.text[:200]}",
            returncode=2,
        )


@pytest.fixture(scope="session")
def seeded_boundary_id(admin_client: httpx.Client) -> int:
    """Id of a real AuthorizationBoundary on the instance under test (#823).

    Document payloads used to hardcode ``authorization_boundary_id: 1`` on the
    assumption that "1 is the standard seed value". That only holds on a freshly
    seeded database. On any long-lived instance the ids have drifted, every
    create fails, and the suite reports failures that look like application bugs
    but are fixture bugs — during #816 verification these cost real time to rule
    out.

    Discovering the id keeps the suite runnable anywhere, including the deployed
    runner in #711. If the instance genuinely has no boundary we exit with a
    clear prerequisite message rather than letting a 4xx surface mid-test as a
    mystery failure.
    """
    response = admin_client.get("/api/v1/authorization_boundaries")
    if not response.is_success:
        pytest.exit(
            f"Could not list authorization boundaries "
            f"({response.status_code}): {response.text[:200]}",
            returncode=2,
        )

    records = response.json().get("data") or []
    if not records:
        pytest.exit(
            "The instance under test has no AuthorizationBoundary, which the "
            "document tests require. Seed one (SPARC_SEED_DEMO=true bin/rails "
            "db:seed) and re-run.",
            returncode=2,
        )
    return records[0]["id"]


# ── Session janitor: sweep orphaned test resources (#635) ─────────────────

# Every resource the suite creates is named with this prefix
# (see tests/api/_document_helpers.py). The janitor deletes ONLY resources whose
# name starts with it — never real data.
_TEST_NAME_PREFIX = "phase2-"

# Top-level, slug-addressable resource collections the suite creates. Nested
# resources (e.g. ksi_validations, attestations) cascade-delete with their
# parent boundary/evidence, so sweeping the parents is sufficient.
_JANITOR_ENDPOINTS = (
    "/api/v1/authorization_boundaries",  # incl. phase2-boundary-* and phase2-ksi-parent-*
    "/api/v1/ssp_documents",
    "/api/v1/sar_documents",
    "/api/v1/sap_documents",
    "/api/v1/poam_documents",
    "/api/v1/cdef_documents",
    "/api/v1/profile_documents",
    "/api/v1/control_catalogs",
    "/api/v1/control_mappings",
    "/api/v1/federation_peers",
)


def _test_slugs(client: httpx.Client, path: str) -> Iterator[str]:
    """Yield the slug of every ``phase2-*`` item in a paginated collection.

    Stops on the first failed/non-dict page so a single bad collection can't
    abort the sweep.
    """
    page = 1
    while True:
        try:
            payload = client.get(path, params={"page": page}).json()
        except (httpx.HTTPError, ValueError):
            return
        if not isinstance(payload, dict):
            return
        for item in payload.get("data", []):
            slug = item.get("slug") or item.get("id")
            if slug and str(item.get("name", "")).startswith(_TEST_NAME_PREFIX):
                yield slug
        if page >= int(payload.get("meta", {}).get("pages", 1) or 1):
            return
        page += 1


def _delete(client: httpx.Client, path: str, slug: str) -> bool:
    """Delete one resource; True if it was removed (or already gone)."""
    try:
        return client.delete(f"{path}/{slug}").status_code in (200, 202, 204, 404)
    except httpx.HTTPError:
        return False


def _sweep_orphans(client: httpx.Client) -> int:
    """Delete every ``phase2-*`` resource across the janitor endpoints.

    Safe by construction: only test-prefixed names are ever deleted. Returns the
    number removed.
    """
    return sum(
        _delete(client, path, slug)
        for path in _JANITOR_ENDPOINTS
        for slug in _test_slugs(client, path)
    )


@pytest.fixture(scope="session", autouse=True)
def _janitor(admin_client: httpx.Client, _instance_is_alive: None) -> Iterator[None]:
    """Sweep orphaned ``phase2-*`` test resources at session start AND end (#635).

    Per-module teardown is correct but not resilient: an interrupted or failed
    run skips it, so orphans (100+ ``phase2-boundary-*`` / ``phase2-ksi-parent-*``
    were found on prod) accumulate on any persistent instance. This makes cleanup
    self-healing — the pre-sweep clears leftovers from prior runs, the post-sweep
    catches anything this run missed. Deletes only test-prefixed resources.
    """
    _sweep_orphans(admin_client)  # pre-sweep: heal orphans from prior interrupted runs
    yield
    _sweep_orphans(admin_client)  # post-sweep: final cleanup regardless of test outcomes


# ── Response-shape helpers ────────────────────────────────────────────────

def assert_paginated_envelope(payload: Any) -> None:
    """Validate a list-endpoint response against the SPARC pagination contract.

    The contract is documented in ``docs/api/pagination.md``: every list
    endpoint returns ``{"data": [...], "meta": {"page", "pages", "count",
    "items"}}``. Helper rather than fixture because pytest fixtures cannot
    take payload arguments.
    """
    assert isinstance(payload, dict), f"Expected dict, got {type(payload).__name__}"
    assert "data" in payload, "Paginated response missing 'data' key"
    assert isinstance(payload["data"], list), "'data' must be a list"
    assert "meta" in payload, "Paginated response missing 'meta' key"
    meta = payload["meta"]
    for key in ("page", "pages", "count", "items"):
        assert key in meta, f"Paginated meta missing '{key}'"


# sparc-k26.1: a FedRAMP rules release, named the way FedRAMP does (CR26.v33).
RULES_RELEASE = re.compile(r"\ACR\d{2}\.v\d+\Z")


def assert_rules_release(release: Any) -> str:
    """Assert ``release`` is a FedRAMP rules release name, and return it."""
    assert isinstance(release, str) and RULES_RELEASE.match(release), release
    return release


def assert_fedramp_file_name(
    response: httpx.Response, stem: str, release: str | None = None
) -> str:
    """Assert the FedRAMP document is named, as an attachment, with its rules release.

    The body is the FedRAMP document itself; the release goes in the file name
    a client saves it under, never inside the document (sparc-k26.1). Without
    ``release``, the name must carry a release name, which is returned.
    """
    disposition = response.headers["Content-Disposition"]
    assert disposition.startswith("attachment"), disposition
    # The boundary's slug leads the name and may itself hold "-fedramp-<stem>-";
    # the greedy prefix anchors on the LAST one, where the release follows.
    named = re.search(rf'filename="[^"]*-fedramp-{re.escape(stem)}-([^"]+)\.json"', disposition)
    assert named, disposition
    assert named.group(1) == (release or assert_rules_release(named.group(1))), disposition
    assert named.group(1) not in response.text
    return named.group(1)


def assert_error_envelope(response: httpx.Response, *, expected_status: int) -> None:
    """Validate an error response against SPARC's error contract.

    Documented in ``docs/api/errors.md``: every non-2xx response carries
    ``{"error": "<message>"}`` and may include ``"details": [...]`` for
    422 validation errors.
    """
    assert response.status_code == expected_status, (
        f"Expected {expected_status}, got {response.status_code}: {response.text[:200]}"
    )
    payload = response.json()
    assert isinstance(payload, dict), "Error response is not a JSON object"
    assert "error" in payload, f"Error response missing 'error' key: {payload}"
    assert isinstance(payload["error"], str) and payload["error"], (
        "'error' field must be a non-empty string"
    )
