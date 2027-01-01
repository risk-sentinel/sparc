module ApplicationHelper
  # #902 — every flash key the app actually sets, mapped to the Bootstrap
  # contextual class that renders it.
  #
  # The layouts used to render `success`/`error`/`warning` only, but Rails'
  # own `redirect_to ..., notice:` / `alert:` shorthand writes `:notice` and
  # `:alert` — so 34 call sites across 12 controllers set a flash that was
  # never displayed. Among them was the evidence upload success notice, which
  # is why a *working* upload still looked like nothing happened (#902).
  #
  # Keep this the single source of truth: a key absent here renders nowhere,
  # silently, which is the bug this constant exists to prevent.
  FLASH_CLASSES = {
    "success" => "alert-success",
    "notice"  => "alert-success",
    "error"   => "alert-danger",
    "alert"   => "alert-danger",
    "warning" => "alert-warning"
  }.freeze

  # Displayable flash entries as [key, css_class, message] triples, in a stable
  # order (success before error before warning) so a request setting several
  # keys renders predictably. Blank messages are dropped — an empty flash
  # should not paint an empty box.
  # #940 — readiness state -> [badge class, label].
  #
  # `not_modelled` gets a NEUTRAL badge, never a failure colour: it means SPARC
  # cannot answer, not that the boundary failed to do something. Colouring it
  # red would blame the user for our gap. (No section uses it today — the one
  # that did, Environments, turned out to be modelled after all.)
  READINESS_BADGES = {
    complete:     [ "badge-ok",   "Complete" ],
    partial:      [ "badge-warn", "Partial" ],
    absent:       [ "badge-fail", "Not started" ],
    not_modelled: [ "badge-info", "Not tracked" ]
  }.freeze

  # Sections where ABSENT is not a failure (owner, 2026-09-12). Leveraged
  # authorizations: a standalone system that inherits nothing is a legitimate
  # posture, not an omission — red would tell a truthful boundary it is broken.
  # It still shows AMBER, because "we inherit nothing" should be a decision
  # someone made rather than a field nobody filled in.
  #
  # #1250 — it read "Not started" in amber while the header still counted it
  # red. It now reads "None (optional)" in a neutral colour, and the summary
  # leaves it out of the red count. The list is BoundaryReadinessService's.
  ABSENT_IS_NOT_A_FAILURE = BoundaryReadinessService::OPTIONAL_SECTIONS

  def readiness_badge(status, section_key = nil)
    state = status.to_s.to_sym
    if state == :absent && ABSENT_IS_NOT_A_FAILURE.include?(section_key.to_s.to_sym)
      return [ "badge-neutral", "None (optional)" ]
    end

    READINESS_BADGES.fetch(state, [ "badge-info", status.to_s.humanize ])
  end

  # FIPS-199 impact level for display: "Moderate", never "fips-199-moderate".
  # The OSCAL vocabulary is what SPARC stores and exports; it is not what a
  # person reads. One definition in SspInformationType (#940).
  def fips_impact_label(value) = SspInformationType.impact_label(value)

  def displayable_flashes
    FLASH_CLASSES.filter_map do |key, css_class|
      message = flash[key]
      next if message.blank?

      [ key, css_class, message ]
    end
  end

  # #784 — per-screen contextual help. Maps a controller (controller_path, so
  # namespaced admin controllers work) to the slug of the User Guide that best
  # covers it. Keys must stay in sync with wiki/User-Guide-*.md filenames; the
  # "?" nav link falls back to the Help Center index when a screen isn't mapped.
  # Guide pages more than one screen points at.
  GUIDE_CATALOGS_AND_BASELINES = "control-catalogs-and-baselines".freeze
  GUIDE_TRUST_STORE = "trust-store".freeze
  GUIDE_CONNECTIONS = "connections-and-received-documents".freeze

  CONTEXTUAL_GUIDE = {
    "home"                     => "getting-oriented",
    "ssp_documents"            => "system-security-plans",
    "sar_documents"            => "assessment-results",
    "sap_documents"            => "assessment-plans",
    "poam_documents"           => "poam",
    "cdef_documents"           => "component-definitions",
    "cdef_coverage"            => "cdef-coverage",
    "profile_documents"        => GUIDE_CATALOGS_AND_BASELINES,
    "control_catalogs"         => GUIDE_CATALOGS_AND_BASELINES,
    "control_mappings"         => GUIDE_CATALOGS_AND_BASELINES,
    "converters"               => "converters-and-imports",
    "authorization_boundaries" => "authorization-boundaries",
    "hdf_triage"               => "hdf-amendment-triage",
    "evidences"                => "evidence-and-attestations",
    "authoritative_sources"    => GUIDE_TRUST_STORE,
    "promotion_queue"          => GUIDE_TRUST_STORE,
    "webauthn_credentials"     => "security-keys",
    "admin/users"              => "administration",
    "admin/roles"              => "administration",
    "admin/service_accounts"   => "administration",
    "admin/organizations"      => "administration",
    # #1354 — the connector: Settings → Connections and a boundary's received documents.
    "admin/exchange_connections"      => GUIDE_CONNECTIONS,
    "admin/exchange_document_sources" => GUIDE_CONNECTIONS,
    "received_documents"              => GUIDE_CONNECTIONS
  }.freeze

  # Slug of the guide most relevant to the current screen, or nil.
  def contextual_help_slug
    CONTEXTUAL_GUIDE[controller_path] || CONTEXTUAL_GUIDE[controller_name]
  end

  # Deep-link to the contextual guide, falling back to the Help Center index.
  def contextual_help_path
    slug = contextual_help_slug
    slug ? help_guide_path(slug) : help_path
  end

  # #796 — every User Guide, for the sidebar "Help & Guides" menu (sorted by
  # title). Memoized per request; the sidebar renders once per page.
  def sidebar_help_guides
    @sidebar_help_guides ||= UserGuideLibrary.all
  end

  # #870 — a small "?" beside a field label, answering the micro-question
  # ("what goes in here?") without sending the operator to a full guide.
  #
  #   <%= f.label :source, class: "form-label" %><%= field_help "Where the
  #       artefact came from — the scanner, system or person that produced it." %>
  #
  # A <button>, not a <span>: it must be reachable by keyboard, and Bootstrap's
  # default tooltip trigger is "hover focus", so tabbing to it shows the text.
  # Help that only appears on hover is invisible to keyboard and touch users.
  #
  # No inline handlers — CSP has no 'unsafe-inline', so the tooltip is wired up
  # by data attributes and initialised on turbo:load in application.js.
  def field_help(text, placement: "top")
    return if text.blank?

    tag.button(
      "?",
      type: "button",
      class: "sparc-field-help",
      tabindex: 0,
      data: { bs_toggle: "tooltip", bs_placement: placement, bs_title: text },
      aria: { label: "Help: #{text}" }
    )
  end

  # #897 — THE HOUSE RULE for rendering a stored value into an href.
  #
  # Escaping is the wrong tool here and it is worth being explicit about why,
  # because "Rails escapes it" is the reflex that let this sit. ERB escaping
  # protects the element BODY and blocks quote-breaking in an attribute; it does
  # nothing about the SCHEME. `<a href="<%= value %>">` with a stored
  # `javascript:alert(1)` renders a working XSS link, fully escaped.
  #
  # So: any stored value reaching a URL position goes through this. It returns
  # the value when the scheme is safe (or absent — a fragment or relative path
  # cannot execute) and nil when it is not, letting the view fall back to
  # rendering plain text rather than a live link.
  #
  # BackMatterResource validates this on write (#897), so this is the guard for
  # rows written BEFORE that validation existed — validation cannot retroactively
  # clean stored data.
  #
  # NIST 800-53: SI-10 (input validation), SC-18 (mobile code), SI-15 (output filtering).
  UNSAFE_URL_SCHEME_REGEX = /\A([a-zA-Z][a-zA-Z0-9+.\-]*):/
  SAFE_URL_SCHEMES = %w[http https mailto].freeze

  def safe_external_url(value)
    url = value.to_s.strip
    return nil if url.blank?

    match = UNSAFE_URL_SCHEME_REGEX.match(url)
    return url if match.nil? # fragment / relative — inert
    return url if SAFE_URL_SCHEMES.include?(match[1].downcase)

    nil
  end

  # #808 — true when the gateway forwarded a verified client cert on THIS
  # request (login page). Same header + success check piv_sessions#create uses,
  # so "button shown" ⟺ "the gateway would accept the cert". The cert is
  # presented at the TLS handshake, so this reflects page-load connection state.
  def piv_certificate_present?
    request.headers[SparcConfig.piv_verify_header].to_s.strip
           .casecmp?(SparcConfig.piv_verify_success)
  end

  # #808 — whether to render the PIV/CAC login button. Always shown when PIV is
  # enabled, unless SPARC_PIV_LOGIN_REQUIRES_CERT gates it on a present cert.
  def show_piv_login_button?
    return false unless SparcConfig.enable_piv?

    piv_certificate_present? || !SparcConfig.piv_login_requires_cert?
  end

  # Status-color palette (hue-named; the same swatch is reused across the
  # *_STATUS_COLORS / *_SEVERITY_COLORS maps below).
  COLOR_GREEN     = "#27ae60".freeze  # success / implemented / passed
  COLOR_BLUE      = "#3498db".freeze  # info / planned / deferred
  COLOR_ORANGE    = "#f39c12".freeze  # partial / in-progress
  COLOR_RED       = "#e74c3c".freeze  # failure / not-implemented
  COLOR_GRAY      = "#95a5a6".freeze  # not-applicable / none
  COLOR_GRAY_DARK = "#7f8c8d".freeze  # default fallback
  COLOR_PURPLE    = "#9b59b6".freeze  # multiple / composite
  COLOR_VIOLET    = "#8e44ad".freeze  # continuous / deep purple
  COLOR_TEAL      = "#16a085".freeze  # authoritative sources
  COLOR_OCEAN     = "#2980b9".freeze  # federation peers
  # #1104 — the rest of the accent vocabulary, so every ACCENT_TOKENS key is a
  # name and a colour has one definition however many maps use it.
  COLOR_EMERALD   = "#2ecc71".freeze  # SCAP/OVAL converter
  COLOR_SILVER    = "#bdc3c7".freeze  # not applicable / not assessed
  COLOR_CARROT    = "#e67e22".freeze  # assessment layer / investigating
  COLOR_PUMPKIN   = "#d35400".freeze  # deviation requested

  LABEL_NONE           = "(None)".freeze
  LABEL_NOT_APPLICABLE = "Not Applicable".freeze

  # #1312 — keyed on the item status labels (SspControlStatement::STATUS_LABELS
  # and "Not set"), the OSCAL states an SSP counts. The first five are the
  # heatmap legend.
  SSP_STATUS_COLORS = {
    "Implemented"    => COLOR_GREEN,
    "Partial"        => COLOR_ORANGE,
    "Planned"        => COLOR_BLUE,
    "Alternative"    => COLOR_PURPLE,
    "Not applicable" => COLOR_GRAY,
    "Not set"        => COLOR_GRAY_DARK
  }.freeze

  SAR_STATUS_COLORS = {
    # Result field values
    "Passed"                => COLOR_GREEN,
    "Pass"                  => COLOR_GREEN,
    "Failed"                => COLOR_RED,
    # Working Status values
    "Final Satisfied"       => COLOR_GREEN,
    "Final - Not Satisfied" => COLOR_RED,
    "Not Satisfied"         => COLOR_ORANGE,
    "Not Specified"         => COLOR_GRAY,
    # Legacy values
    "Partial"               => COLOR_ORANGE,
    "Fail"                  => COLOR_RED,
    "Not Tested"            => COLOR_GRAY,
    LABEL_NOT_APPLICABLE        => COLOR_SILVER
  }.freeze

  # #1047 — a decorative colour delivered as a CLASS instead of an interpolated
  # `style=`, which does not survive removing `style-src 'unsafe-inline'`.
  #
  # KEYED ON THE HEX, not on the status. Keying it on the semantic variant would
  # have been tidier and would have changed what renders: `*_status_color` falls
  # back to COLOR_GRAY_DARK (#7f8c8d) for an unrecognised status, while
  # `*_status_variant` falls back to "neutral", which is COLOR_GRAY (#95a5a6).
  # Same input, different colour — a silent shade change on exactly the rows
  # whose data is unexpected. Taking the hex the existing helper already returned
  # makes the mapping exact by construction: the colour cannot drift, because it
  # is the same value, only delivered differently.
  #
  # An unmapped hex falls back to `slate`, which IS COLOR_GRAY_DARK, so an
  # unrecognised colour degrades to the same grey the helpers already use.
  ACCENT_TOKENS = {
    COLOR_GREEN     => "green",
    COLOR_BLUE      => "blue",
    COLOR_ORANGE    => "orange",
    COLOR_RED       => "red",
    COLOR_GRAY      => "gray",
    COLOR_GRAY_DARK => "slate",
    COLOR_EMERALD   => "emerald",
    COLOR_PURPLE    => "purple",
    COLOR_VIOLET    => "violet",
    COLOR_TEAL      => "teal",
    COLOR_OCEAN     => "ocean",
    COLOR_SILVER    => "silver",
    # POA&M risk_status uses two oranges the other status maps do not: without
    # these, accent_class falls back to slate and silently greys them.
    COLOR_CARROT    => "carrot",
    COLOR_PUMPKIN   => "pumpkin"
  }.freeze

  # `accent_class(ssp_status_color(status))` -> "sparc-accent--green".
  # Pair with .sparc-border-l-3 / -4 / .sparc-accent-text / .sparc-accent-bg,
  # which read `var(--sparc-accent)`.
  def accent_class(hex)
    "sparc-accent--#{ACCENT_TOKENS[hex] || 'slate'}"
  end

  def ssp_status_color(status, _count = 0)
    SSP_STATUS_COLORS[status] || COLOR_GRAY_DARK
  end

  def sar_status_color(status, _count = 0)
    SAR_STATUS_COLORS[status] || COLOR_GRAY_DARK
  end

  # Semantic variant keys for .sparc-status--<variant> (WORM, #599 Round 2).
  # The *_color maps above stay for decorative fills (heatmap bars, legends);
  # these drive AA-correct badge text. Same domain space, no hex.
  SSP_STATUS_VARIANTS = {
    "Implemented"    => "success",
    "Partial"        => "warning",
    "Planned"        => "info",
    "Alternative"    => "purple",
    "Not applicable" => "neutral",
    "Not set"        => "neutral"
  }.freeze

  SAR_STATUS_VARIANTS = {
    "Passed"                => "success",
    "Pass"                  => "success",
    "Failed"                => "danger",
    "Final Satisfied"       => "success",
    "Final - Not Satisfied" => "danger",
    "Not Satisfied"         => "warning",
    "Not Specified"         => "neutral",
    "Partial"               => "warning",
    "Fail"                  => "danger",
    "Not Tested"            => "neutral",
    LABEL_NOT_APPLICABLE        => "neutral"
  }.freeze

  def ssp_status_variant(status, _count = 0)
    SSP_STATUS_VARIANTS[status] || "neutral"
  end

  # #1312 — an item's OSCAL status token ("planned") to its badge variant.
  def ssp_item_status_variant(status)
    ssp_status_variant(SspResponseProgress::ItemSummary.label(status))
  end

  # #1088 — the OSCAL component-type vocabulary, mapped centrally.
  #
  # This was a two-way ternary in the view:
  #
  #     comp.component_type == 'this-system' ? 'purple' : 'info'
  #
  # which is what the issue means by "cannot be reasoned about or themed with
  # the rest" — every other type→variant mapping in this file is a table, and
  # this one was an inline conditional that collapsed nine OSCAL types into two
  # colours. `validation` read as `info`, identical to `software`, on the very
  # screen #998 added it to.
  #
  # `this-system` keeps PURPLE deliberately. Purple is a settled variant
  # (`sparc-theme.css:815`, with its AA-verified dark pair at 824) and it is the
  # right signal here: `this-system` is the component that IS the system, not a
  # part of it, and that distinction is the one a reader most needs. #1088 called
  # purple unsettled; that is true of #950's BUTTON schema and not of the badge
  # palette, which is a separate, deliberately different vocabulary
  # (`sparc-theme.css:3886`).
  SSP_COMPONENT_TYPE_VARIANTS = {
    SspComponent::THIS_SYSTEM => "purple",
    "validation"        => "success",
    "software"          => "info",
    "hardware"          => "info",
    "service"           => "info",
    "policy"            => "neutral",
    "process-procedure" => "neutral",
    "plan"              => "neutral",
    "guidance"          => "neutral",
    "standard"          => "neutral"
  }.freeze

  def ssp_component_type_variant(component_type)
    SSP_COMPONENT_TYPE_VARIANTS[component_type.to_s] || "neutral"
  end

  def sar_status_variant(status, _count = 0)
    SAR_STATUS_VARIANTS[status] || "neutral"
  end

  CDEF_SEVERITY_COLORS = {
    "high"   => COLOR_RED,
    "medium" => COLOR_ORANGE,
    "low"    => COLOR_BLUE,
    "info"   => COLOR_GRAY
  }.freeze

  def cdef_severity_color(severity)
    CDEF_SEVERITY_COLORS[severity.to_s.downcase] || COLOR_GRAY_DARK
  end

  CDEF_SEVERITY_VARIANTS = {
    "high"   => "danger",
    "medium" => "warning",
    "low"    => "info",
    "info"   => "neutral"
  }.freeze

  def cdef_severity_variant(severity)
    CDEF_SEVERITY_VARIANTS[severity.to_s.downcase] || "neutral"
  end

  SAP_METHOD_COLORS = {
    "examine"   => COLOR_BLUE,
    "interview" => COLOR_ORANGE,
    "test"      => COLOR_RED,
    "multiple"  => COLOR_PURPLE,
    LABEL_NONE    => COLOR_GRAY
  }.freeze

  def sap_method_color(method)
    m = method.to_s
    return SAP_METHOD_COLORS["multiple"] if m.include?(",")
    SAP_METHOD_COLORS[m] || COLOR_GRAY_DARK
  end

  SAP_METHOD_VARIANTS = {
    "examine"   => "info",
    "interview" => "warning",
    "test"      => "danger",
    "multiple"  => "purple",
    LABEL_NONE    => "neutral"
  }.freeze

  def sap_method_variant(method)
    m = method.to_s
    return "purple" if m.include?(",")
    SAP_METHOD_VARIANTS[m] || "neutral"
  end

  # Objective rollup colors -- used by both SAP and SAR show pages for the
  # secondary "Status by Control Family" heatmap. Mirrors the per-row pill
  # colors in _objectives_table partials so legend and cells match.
  SAP_OBJECTIVE_STATUS_COLORS = {
    "failed"         => COLOR_RED,
    "in-progress"    => COLOR_ORANGE,
    "pending"        => COLOR_GRAY,
    "passing"        => COLOR_GREEN,
    "not_applicable" => COLOR_GRAY_DARK,
    "not_assessed"   => COLOR_SILVER
  }.freeze

  def sap_objective_status_color(status)
    SAP_OBJECTIVE_STATUS_COLORS[status.to_s] || COLOR_GRAY_DARK
  end
  alias_method :sar_objective_status_color, :sap_objective_status_color

  SAP_OBJECTIVE_STATUS_VARIANTS = {
    "failed"         => "danger",
    "in-progress"    => "warning",
    "pending"        => "neutral",
    "passing"        => "success",
    "not_applicable" => "neutral",
    "not_assessed"   => "neutral"
  }.freeze

  def sap_objective_status_variant(status)
    SAP_OBJECTIVE_STATUS_VARIANTS[status.to_s] || "neutral"
  end
  alias_method :sar_objective_status_variant, :sap_objective_status_variant

  PROFILE_PRIORITY_COLORS = {
    "P1"     => COLOR_RED,
    "P2"     => COLOR_ORANGE,
    "P3"     => COLOR_BLUE,
    LABEL_NONE => COLOR_GRAY
  }.freeze

  def profile_priority_color(priority)
    PROFILE_PRIORITY_COLORS[priority.to_s] || COLOR_GRAY_DARK
  end

  PROFILE_PRIORITY_VARIANTS = {
    "P1"     => "danger",
    "P2"     => "warning",
    "P3"     => "info",
    LABEL_NONE => "neutral"
  }.freeze

  def profile_priority_variant(priority)
    PROFILE_PRIORITY_VARIANTS[priority.to_s] || "neutral"
  end

  AB_STATUS_COLORS = {
    "draft"         => COLOR_GRAY,
    "active"        => COLOR_BLUE,
    "authorized"    => COLOR_GREEN,
    "deauthorized"  => COLOR_RED
  }.freeze

  # The authorization boundaries the Enterprise menu lists: the ones this user
  # may see (#1245, AuthorizationBoundary.visible_to), the same set as the
  # sidebar and the boundary list.
  def nav_authorization_boundaries
    return [] unless defined?(current_user) && current_user

    AuthorizationBoundary.visible_to(current_user).order(:name).limit(10)
  end

  def ab_status_color(status)
    AB_STATUS_COLORS[status.to_s] || COLOR_GRAY_DARK
  end

  AB_STATUS_VARIANTS = {
    "draft"        => "neutral",
    "active"       => "info",
    "authorized"   => "success",
    "deauthorized" => "danger"
  }.freeze

  def ab_status_variant(status)
    AB_STATUS_VARIANTS[status.to_s] || "neutral"
  end

  # #1248 — how close a boundary's next authorization decision is, as ONE rule
  # the boundary list, its cards and the boundary page header all read (owner,
  # 2026-10-22): a warning within 90 days, red once the date has passed.
  NEXT_DECISION_WARNING_DAYS = 90
  NEXT_DECISION_STATES = {
    overdue:   { variant: "danger",  note: "Past due" },
    due_soon:  { variant: "warning", note: "Due within #{NEXT_DECISION_WARNING_DAYS} days" },
    scheduled: { variant: "neutral", note: nil },
    unreadable: { variant: "neutral", note: "Not a YYYY-MM-DD date" }
  }.freeze

  # :none, :overdue, :due_soon, :scheduled, or :unreadable (a legacy value
  # that is not an ISO date).
  def next_decision_state(value, today: Date.current)
    return :none if value.blank?

    date = Date.iso8601(value.to_s)
    return :overdue if date < today
    return :due_soon if date <= today + NEXT_DECISION_WARNING_DAYS

    :scheduled
  rescue Date::Error
    :unreadable
  end

  # The next decision date as a badge, or an em dash when there is none.
  def next_decision_badge(boundary)
    value = boundary.next_decision_date
    state = next_decision_state(value)
    return tag.span("—", class: "text-body-secondary", data: { next_decision: "none" }) if state == :none

    style = NEXT_DECISION_STATES.fetch(state)
    tag.span(value, class: "sparc-status sparc-status--#{style[:variant]}",
                    title: style[:note], data: { next_decision: state })
  end

  # Safe avatar image tag — falls back to initials if blob is missing from storage
  # #1056 — render the image only if the FILE is actually there.
  #
  # `attached?` and `blob.persisted?` are both DB-level: the attachment row and
  # the blob row survive perfectly well after the underlying object is gone.
  # SPARC then emitted an <img> for a file that 404s, and because the avatar is
  # in the navbar that was a console error on EVERY authenticated page. It has
  # broken the smoke suite three times (130 failures / 521 x 404 most recently)
  # and reads as a catastrophic regression while meaning nothing.
  #
  # It is reachable in production, not just locally: storage migrated, a bucket
  # restored from a backup predating the upload, a lifecycle rule expiring an
  # object, or an operator deleting one.
  def safe_avatar_tag(user, **options)
    return content_tag(:span, user.initials) unless avatar_file_present?(user)

    begin
      # sparc-1iq — through SPARC's storage proxy, not the redirect route: on
      # S3 the redirect sends the browser to the bucket's origin, which the CSP
      # (img-src 'self' data:) blocks, and which is a third-party request.
      image_tag rails_storage_proxy_path(user.avatar), **options
    rescue StandardError
      content_tag(:span, user.initials)
    end
  end

  # Existence is checked against the storage service, which costs a `stat` on
  # Disk but a HEAD REQUEST on S3 — and the navbar renders the avatar twice per
  # page. So the answer is memoized for the request and cached by blob key.
  #
  # Caching by key is safe in both directions: re-attaching creates a NEW blob
  # with a new key, so a cached "missing" can never outlive the upload that
  # fixes it.
  def avatar_file_present?(user)
    return false unless user.respond_to?(:avatar) && user.avatar.attached?

    blob = user.avatar.blob
    return false unless blob&.persisted? && blob.key.present?

    @avatar_file_present ||= {}
    return @avatar_file_present[blob.key] if @avatar_file_present.key?(blob.key)

    @avatar_file_present[blob.key] =
      Rails.cache.fetch("avatar_blob_present/#{blob.key}", expires_in: 5.minutes) do
        blob.service.exist?(blob.key)
      end
  rescue StandardError
    # A storage backend that cannot answer is not a reason to render a broken
    # image — fall back to initials, which always work.
    false
  end

  # Sidebar: the organizations to list. An administrator sees every active
  # one. Anyone else sees their own, plus any organization holding a boundary
  # they may see (#1245): a Global Viewer reads every boundary, and those must
  # have somewhere to appear.
  def sidebar_organizations
    return [] unless defined?(current_user) && current_user
    return Organization.where(status: :active).order(:name) if current_user.instance_administrator?

    visible_org_ids = AuthorizationBoundary.visible_to(current_user).where.not(organization_id: nil)
                                           .distinct.pluck(:organization_id)
    Organization.where(status: :active)
                .where(id: current_user.organization_ids + visible_org_ids)
                .order(:name)
  end

  # #1245 — an organization's boundaries in the sidebar: only those this user
  # may see. It listed every boundary in the organization, disclosing other
  # systems' names and statuses to people with no role on them.
  def sidebar_boundaries(organization)
    AuthorizationBoundary.visible_to(current_user).where(organization: organization).order(:name)
  end

  # How many boundaries an organization shows before the rest fold away (#951).
  SIDEBAR_BOUNDARY_PAGE_SIZE = 10

  # Sidebar: Resources, split into the ones that stay top-level and the OSCAL
  # reference set that nests (#951).
  #
  # Grouped by HOST rather than by title. The shipped list happens to prefix six
  # entries with "OSCAL", but operators add their own through `SPARC_RESOURCES`
  # (#914), and a title-prefix rule would scatter those unpredictably — someone
  # else's "OSCAL Notes" would be swept into the nest while a NIST link titled
  # differently would not. The host is a fact about where the link goes.
  #
  # Nesting these is what stops nine external links pushing Help & Guides off
  # the bottom of the pane.
  OSCAL_REFERENCE_HOST = "pages.nist.gov"

  def sidebar_resource_groups
    resources = Array(SparcConfig.resources)
    nested, top_level = resources.partition do |resource|
      # The host must BE the reference host or a subdomain of it. A bare
      # `end_with?` is an incomplete check: "evilpages.nist.gov" ends with
      # "pages.nist.gov", so a lookalike host supplied through SPARC_RESOURCES
      # would be filed under the NIST group as though NIST published it.
      host = URI.parse(resource["href"].to_s).host.to_s.downcase
      host == OSCAL_REFERENCE_HOST || host.end_with?(".#{OSCAL_REFERENCE_HOST}")
    rescue URI::InvalidURIError
      false
    end
    { top_level: top_level, nested: nested }
  end

  # #1039 — one definition of "may this user change authoritative sources".
  # The controller guards with the same pair; a view that reimplemented the
  # check would be a second copy to keep in step, and the failure mode is a
  # button that renders and then 302s.
  def can_write_sources?
    return false unless current_user
    current_user.instance_administrator? || current_user.has_permission?("back_matter.write")
  end
end
