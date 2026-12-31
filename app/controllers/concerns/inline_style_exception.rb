# frozen_string_literal: true

# #1109 — the ONE definition of "this response may use inline <style>".
#
# style-src carries no 'unsafe-inline' (config/initializers/content_security_policy.rb).
# One response renders content that styles itself and cannot carry the page
# nonce: public/404.html, a static file with its own <style> block, which
# HelpController serves for an unknown guide. (The Mermaid diagrams on the OSCAL
# overview and the help guides needed it too, until sparc-1iq drew them ahead of
# time as SVG images.)
#
# For it, style-src gains 'unsafe-inline' and LOSES its nonce, because a
# browser ignores 'unsafe-inline' whenever the directive also carries a nonce.
# script-src is untouched and keeps its nonce, so scripts stay as strict as on
# every other page. None of these responses renders user-supplied content.
#
# NIST 800-53: SC-18 (Mobile Code — CSP).
module InlineStyleException
  extend ActiveSupport::Concern

  STYLE_SOURCES = [ :self, :unsafe_inline, "https://cdn.jsdelivr.net" ].freeze

  class_methods do
    # Declares the exception for the given actions, with before_action options
    # (only:, if:, unless:).
    def allow_inline_styles(**options)
      before_action(**options) { allow_inline_styles! }
    end
  end

  private

  # Applies the exception to the current response. @inline_style_exception
  # makes the layout load this page, and the next one, without Turbo Drive: a
  # Drive visit keeps the previous document's CSP, so the header set here would
  # not apply on the way in, and would linger on the way out.
  def allow_inline_styles!
    @inline_style_exception = true
    policy = current_content_security_policy
    policy.style_src(*STYLE_SOURCES)
    request.content_security_policy = policy
    request.content_security_policy_nonce_directives = %w[script-src]
  end
end
