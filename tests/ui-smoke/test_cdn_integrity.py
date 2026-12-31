"""UI smoke: Chrome loads SPARC's own front-end libraries (sparc-1iq).

Until sparc-1iq, Bootstrap and cropperjs came from cdn.jsdelivr.net with an
integrity hash on each tag. SPARC now serves its own vendored copies of those
files (lib/data/vendor/provenance.json, checked by
spec/lib/vendored_libraries_spec.rb).
This opens the profile page, where the avatar cropper runs, and has Chrome
import the cropperjs module through the page's own importmap: the module must
resolve to SPARC's origin and load. It also checks that Bootstrap's script ran,
which the modals, dropdowns and the help drawer all depend on.

That no tag or importmap entry points off-site, on both layouts, is at the
request layer: spec/requests/cdn_subresource_integrity_spec.rb. That no page
fetches anything from another origin is held suite-wide by conftest's
_no_third_party_requests fixture.

Selectors verified against config/importmap.rb, app/views/layouts/application.html.erb
and app/javascript/controllers/avatar_crop_controller.js.
"""

from __future__ import annotations

import json
from urllib.parse import urljoin, urlparse

import pytest

from helpers import assert_no_csp_violations, record_csp

pytestmark = pytest.mark.authenticated


def test_chrome_loads_cropperjs_and_bootstrap_from_sparc(authed_page, base_url):
    page = authed_page
    record_csp(page)
    page.goto(f"{base_url}/profile/edit")
    page.wait_for_load_state("networkidle")

    importmap = json.loads(page.locator("script[type='importmap']").text_content())
    cropper = urljoin(page.url, importmap["imports"]["cropperjs"])
    assert urlparse(cropper).netloc == urlparse(base_url).netloc, (
        f"the cropperjs pin points off-site: {cropper}"
    )
    assert "/assets/cropperjs-" in cropper, (
        f"the cropperjs pin is not SPARC's fingerprinted copy: {cropper}"
    )

    loaded = page.evaluate(
        "() => import('cropperjs').then(m => typeof m.default, e => 'refused: ' + e.message)"
    )
    assert loaded == "function", f"Chrome did not load SPARC's cropperjs module: {loaded}"
    assert page.evaluate("() => typeof window.bootstrap?.Modal") == "function", (
        "Bootstrap's script bundle did not run"
    )
    assert_no_csp_violations(page, during="loading SPARC's cropperjs and Bootstrap")
