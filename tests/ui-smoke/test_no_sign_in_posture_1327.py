"""#1327 — an instance with no sign-in method configured fails closed, proven on a real deployment.

Until v1.17.12 an instance with every sign-in method off skipped authorization
entirely: every page opened to an anonymous visitor, and an API request with no
token was signed in as the first user. Every gate ran with a method configured,
so nothing ever looked. The request spec
(`spec/requests/no_sign_in_method_fails_closed_1327_spec.rb`) walks every route
against stubs; only this file runs against a real container.

## Posture: declared, then confirmed

The runner DECLARES the posture with `SPARC_SMOKE_NO_SIGN_IN` (`1` = the target
has no sign-in method, `0` or unset = it has one), and the file CONFIRMS it
against `/login` before asserting anything. A disagreement fails loudly.

- On a normal stack (the gate's fresh and preserved legs) the no-method checks
  skip WITH A REASON, and one check still runs: `/login` must not claim
  sign-in is unset.
- On the no-method leg the whole file runs:

      # stack with every SPARC_ENABLE_* off and no OIDC/LDAP/GitHub/GitLab credential
      SPARC_SMOKE_NO_SIGN_IN=1 uv run pytest test_no_sign_in_posture_1327.py \\
          test_public_controls_974.py --browser chromium -rfs

  test_public_controls_974.py runs on that leg too: its invariants hold in every
  posture.
"""

from __future__ import annotations

import os

import httpx
import pytest

from conftest import BASE_URL
from helpers import accept_consent_banner, smoke_tls_verify

NOT_SET_UP = "Sign-in is not set up on this instance."

# Pages that are never reachable without identification. Each must redirect to
# /login on a no-method instance, exactly as for any signed-out visitor.
PRIVATE_PAGES = [
    ("home", "/"),
    ("ssp index", "/ssp_documents"),
    ("sap index", "/sap_documents"),
    ("sar index", "/sar_documents"),
    ("poam index", "/poam_documents"),
    ("evidence index", "/evidences"),
    ("boundaries", "/authorization_boundaries"),
    ("admin users", "/admin/users"),
    ("new catalog (write)", "/control_catalogs/new"),
    ("new boundary (write)", "/authorization_boundaries/new"),
]

# No token, no access — the path that used to sign the caller in as User.first.
API_PATHS = [
    "/api/v1/ssp_documents",
    "/api/v1/authorization_boundaries",
    "/api/v1/users",
    "/api/v1/control_catalogs",
]


@pytest.fixture(scope="module")
def anon() -> httpx.Client:
    with httpx.Client(
        base_url=BASE_URL, verify=smoke_tls_verify(), timeout=60.0, follow_redirects=False
    ) as client:
        yield client


@pytest.fixture(scope="module")
def no_sign_in(anon: httpx.Client) -> bool:
    """Declared posture, confirmed against the running app."""
    declared = os.environ.get("SPARC_SMOKE_NO_SIGN_IN", "0") == "1"
    observed = NOT_SET_UP in anon.get("/login").text
    if declared != observed:
        pytest.fail(
            f"posture mismatch: SPARC_SMOKE_NO_SIGN_IN={'1' if declared else '0'} but /login "
            f"{'says' if observed else 'does not say'} sign-in is not set up. Recreate the "
            f"container after changing its sign-in settings, or fix the declaration."
        )
    return declared


@pytest.fixture
def require_no_sign_in(no_sign_in: bool) -> None:
    if not no_sign_in:
        pytest.skip(
            "target has a sign-in method configured; the no-method leg runs this "
            "with SPARC_SMOKE_NO_SIGN_IN=1 (#1327)"
        )


def test_login_claims_unset_only_when_it_is(anon, no_sign_in):
    """Runs in every posture: the message appears exactly when no method is configured."""
    assert (NOT_SET_UP in anon.get("/login").text) is no_sign_in


@pytest.mark.usefixtures("require_no_sign_in")
class TestNoSignInMethod:
    def test_login_says_so_and_offers_nothing(self, page, base_url):
        page.goto(f"{base_url}/login")
        # The consent banner (#190) still gates the login card, as on any
        # instance; the visitor accepts it and then reads the message.
        accept_consent_banner(page)
        assert page.get_by_test_id("sign-in-not-set-up").is_visible()
        assert page.locator("input[type=password]").count() == 0
        assert "SPARC_ENABLE_" not in page.content()

    @pytest.mark.parametrize(("label", "path"), PRIVATE_PAGES)
    def test_private_page_sends_visitor_to_login(self, anon, label, path):
        resp = anon.get(path)
        assert resp.status_code in (301, 302, 303), f"{label}: answered {resp.status_code}"
        assert resp.headers.get("location", "").endswith("/login"), (
            f"{label}: redirected to {resp.headers.get('location')!r}, not /login"
        )

    @pytest.mark.parametrize("path", API_PATHS)
    def test_api_without_token_is_refused(self, anon, path):
        resp = anon.get(path)
        assert resp.status_code == 401, f"{path}: answered {resp.status_code} with no token"
