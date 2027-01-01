# frozen_string_literal: true

# Content-Security-Policy (CSP) header configuration.
#
# Enforced as of v1.7.0 (#514). All inline <script> blocks across app/views
# carry a nonce="<%= content_security_policy_nonce %>" attribute; the
# nonce-generator below injects matching nonce-<value> into the script-src
# directive at request time. Pages without nonce'd inline scripts have no
# inline JS to begin with, so they're unaffected by the enforce flip.
#
# style-src carries no 'unsafe-inline' as of #1109 (the end of the #1047 sweep):
# no view or Stimulus-built markup carries a style= attribute, which the CSP
# would now block. Styles are classes in sparc-theme.css; a style set through
# the CSSOM (element.style) is not governed by style-src and still applies.
# A response that renders self-styling content keeps 'unsafe-inline' in
# style-src only, through ONE definition, InlineStyleException: today that is
# the help 404, a static file with its own <style>. (The OSCAL overview and the
# help guides needed it for Mermaid until sparc-1iq drew their diagrams ahead
# of time as SVG images.)
# spec/views/inline_style_ratchet_spec.rb holds views at zero (mailers exempt:
# email is not rendered under this header).
#
# Deferred to follow-up #528 (post-v1.7.0):
#   - Refactor remaining inline scripts into Stimulus controllers / ES modules
#   - Add report-uri / report-to + collector backend
#   - Trusted Types adoption
#
# References:
#   NIST SP 800-53  SC-8, SC-18
#   OWASP CSP Cheat Sheet
#   https://guides.rubyonrails.org/security.html#content-security-policy-header

Rails.application.configure do
  config.content_security_policy do |policy|
    # sparc-1iq (ADR-0001) — a page loads scripts, styles, fonts and images
    # from SPARC alone: no CDN, and no https: wildcard for images. NIST 800-53
    # SC-7, SR-11. data: stays only where measured: Bootstrap's and cropper's
    # stylesheets draw images from data: URIs, and the avatar crop previews a
    # photo as one. No stylesheet declares an @font-face, so fonts need none.
    policy.default_src :self
    policy.script_src  :self
    # NIST 800-53 SI-10 / SC-18 — no inline style attribute is honoured (#1109).
    policy.style_src   :self
    policy.font_src    :self
    policy.img_src     :self, :data
    policy.connect_src :self
    policy.object_src  :none
    policy.frame_ancestors :self
    policy.base_uri    :self
    # Strict 'self' globally. The login page relaxes this per-controller to
    # allow OAuth POST-redirects to enabled IdPs — see #593 and
    # SessionsController#new (SparcConfig.oauth_form_action_origins).
    policy.form_action :self

    # Violation reporting (#528, epic #650). Browsers POST a report to this
    # same-origin endpoint whenever a directive is violated, so CSP breakage
    # becomes self-surfacing telemetry instead of a silent per-user console
    # error. report-uri is exempt from connect-src. The newer Reporting-API
    # report-to (with a Reporting-Endpoints header) is tracked in #528.
    policy.report_uri "/security/csp-violations"
  end

  # Per-request random nonce (#514). The previous generator used
  # request.session.id.to_s — predictable and shared across requests in
  # the same session, which weakens CSP: an attacker who learns the
  # session id can craft inline scripts that the nonce-allowlist accepts.
  # SecureRandom.base64(16) produces a fresh 128-bit nonce per request.
  config.content_security_policy_nonce_generator = ->(_request) { SecureRandom.base64(16) }
  # style-src carries the nonce too (#1109), which is Rails' default. The one
  # inline <style> the pages rely on is Turbo's progress bar, which reads this
  # nonce from csp_meta_tag. A style= ATTRIBUTE cannot carry a nonce, so it
  # stays blocked.
  config.content_security_policy_nonce_directives = %w[script-src style-src]

  # Enforcing mode as of v1.7.0 (#514). Violations are now BLOCKED, not
  # just reported. All inline <script> tags in app/views carry a matching
  # nonce attribute via content_security_policy_nonce; pages without
  # inline scripts have no script-src risk to begin with.
  config.content_security_policy_report_only = false
end
