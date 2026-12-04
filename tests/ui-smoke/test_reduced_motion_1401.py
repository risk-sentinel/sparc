"""#1401 — motion respects prefers-reduced-motion, and nothing breaks without it.

Sonar css:S9440 asked for the flash slide/fade and the card lifts to run only
when the user has not asked for less motion. The flash is the one with a
behavioural edge: flash_controller.js removed a dismissed message on
`animationend`, which never fires when no animation runs. These tests prove
both directions: with reduced motion the message has no animation and is
removed at once; without it the animation still runs and the message is still
removed when it ends.
"""

from __future__ import annotations

import pytest

INJECT_FLASH = """
() => {
  document.querySelectorAll('.flash-container[data-test-1401]').forEach(e => e.remove());
  const box = document.createElement('div');
  box.className = 'flash-container';
  box.dataset.controller = 'flash';
  box.dataset.test1401 = '1';
  box.innerHTML = '<div class="alert alert-danger alert-dismissible fade show flash"'
    + ' data-flash-target="message" role="alert" id="flash-1401">Probe'
    + '<button type="button" class="btn-close" data-action="click->flash#dismiss"'
    + ' aria-label="Dismiss error"></button></div>';
  document.body.appendChild(box);
}
"""


def _dashboard(page):
    page.goto("/")
    page.wait_for_load_state("networkidle")
    page.evaluate(INJECT_FLASH)
    # Stimulus connects the injected controller on its next mutation pass.
    page.wait_for_timeout(200)
    return page.locator("#flash-1401")


@pytest.mark.parametrize(
    ("motion", "animation"),
    [("reduce", "none"), ("no-preference", "flash-slide-in")],
)
def test_flash_animation_follows_the_motion_preference(authed_page, motion, animation):
    authed_page.emulate_media(reduced_motion=motion)
    flash = _dashboard(authed_page)
    name = flash.evaluate("el => getComputedStyle(el).animationName")
    assert name == animation, f"reduced_motion={motion}: flash animation is {name!r}"


@pytest.mark.parametrize("motion", ["reduce", "no-preference"])
def test_dismissed_flash_is_removed_in_either_posture(authed_page, motion):
    authed_page.emulate_media(reduced_motion=motion)
    flash = _dashboard(authed_page)
    flash.locator("button.btn-close").click()
    # 0.4s fade without reduced motion; immediate with it.
    authed_page.wait_for_timeout(100 if motion == "reduce" else 900)
    assert flash.count() == 0, (
        f"reduced_motion={motion}: the dismissed flash is still in the page "
        "(it waited for an animationend that never fired)"
    )


@pytest.mark.parametrize(
    ("motion", "expect_transition"),
    [("reduce", False), ("no-preference", True)],
)
def test_card_lift_follows_the_motion_preference(authed_page, motion, expect_transition):
    authed_page.emulate_media(reduced_motion=motion)
    authed_page.goto("/")
    authed_page.wait_for_load_state("networkidle")
    cards = authed_page.locator(".sparc-section-card")
    if cards.count() == 0:
        # The v2 Overview has no section cards; the Help index's guide cards
        # lift under the same reduced-motion rule, on both lines.
        authed_page.goto("/help")
        authed_page.wait_for_load_state("networkidle")
        cards = authed_page.locator(".sparc-guide-card")
    if cards.count() == 0:
        pytest.skip("no lifting card (.sparc-section-card or .sparc-guide-card) to check")
    prop = cards.first.evaluate("el => getComputedStyle(el).transitionProperty")
    has_transform = "transform" in prop
    assert has_transform is expect_transition, (
        f"reduced_motion={motion}: section card transition-property is {prop!r}"
    )
