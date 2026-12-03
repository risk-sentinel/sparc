# frozen_string_literal: true

require "rails_helper"

# #1327 — with no sign-in method configured, SPARC fails closed.
#
# Until v1.17.12 that configuration skipped authorization altogether: every page
# opened to an anonymous visitor and an API request with no token was signed in
# as `User.first`. Nothing caught it, because every spec and every gate ran with
# a method configured.
#
# This spec walks EVERY route of the application on an instance with no sign-in
# method and asserts the rule:
#
#   * a web route sends the visitor to /login;
#   * an API route answers 401;
#   * the library reads (catalogs, baselines, component definitions, mappings,
#     converters) follow SPARC_PUBLIC_CATALOGS and nothing else;
#   * the only other routes reachable without identification are the ones in
#     PUBLIC below, each with its reason. That list is the AC-14 record: the
#     actions SPARC permits without identification or authentication.
#
# A new route that answers anything else fails here, including a controller
# that forgets its guard. Adding a route to PUBLIC is a security decision and is
# reviewed as one.
#
# NIST 800-53: AC-3 Access Enforcement, AC-14 Permitted Actions without
# Identification or Authentication, IA-2 Identification and Authentication.
RSpec.describe "No sign-in method configured fails closed (#1327)", type: :request do
  include_context "no sign-in method configured"

  # controller => actions (or :all), with the reason each is reachable without
  # identification. Keep this list short and every reason true.
  public_routes = {
    "sessions"                  => [ %w[new create], "the sign-in page itself, which says sign-in is not set up" ],
    "omniauth_callbacks"        => [ :all, "OIDC/GitHub/GitLab sign-in callbacks; refuse when the provider is off" ],
    "piv_sessions"              => [ :all, "PIV sign-in; refuses when PIV is off" ],
    "webauthn_sessions"         => [ :all, "FIDO2 sign-in; refuses when FIDO2 is off" ],
    "password_resets"           => [ :all, "password reset for local accounts; no effect without local sign-in" ],
    "registrations"             => [ :all, "self-registration; refused unless registration is enabled" ],
    "about"                     => [ %w[index quickstart resources], "public product information, no instance data" ],
    "health"                    => [ :all, "liveness and readiness probes for the load balancer" ],
    "security/csp_reports"      => [ :all, "write-only CSP violation beacon from the browser" ],
    "api/v1/exchange_pushes"    => [ :all, "provider push, authenticated by its own pinned Ed25519 signature" ],
    "api/v1/sessions"           => [ :all, "turns an API token into a session; still requires the token" ]
  }.freeze

  framework_prefixes = %w[rails/ active_storage/ action_mailbox/ turbo/].freeze

  library_reads = {
    "/control_catalogs" => "catalogs", "/profile_documents" => "baselines",
    "/cdef_documents" => "component definitions", "/control_mappings" => "mappings",
    "/converters" => "converters"
  }.freeze

  # A placeholder for each path parameter that satisfies the route's own
  # constraint, so the request reaches the route rather than missing it.
  samples = [ "1", "00000000-0000-0000-0000-000000000001", "image.png", "ksi", "KSI-ABC" ].freeze
  dead = []
  unfillable = []

  routes = Rails.application.routes.routes.filter_map do |route|
    controller = route.defaults[:controller]
    action = route.defaults[:action]
    next if controller.nil? || framework_prefixes.any? { |p| controller.start_with?(p) }

    actions, = public_routes[controller]
    next if actions == :all || Array(actions).include?(action)

    # A route to an action the controller does not have answers 404 from the
    # router, before any controller code runs: nothing to protect. Recorded,
    # and held at none (below).
    klass = "#{controller.camelize}Controller".safe_constantize
    unless klass&.new&.available_action?(action)
      dead << "#{controller}##{action}"
      next
    end

    path = route.path.spec.to_s.gsub(/\([^()]*\)/, "").gsub(/\*\w+/, "x")
    path = path.gsub(/:(\w+)/) do
      requirement = route.requirements[Regexp.last_match(1).to_sym]
      value = requirement ? samples.find { |v| v.match?(/\A(?:#{requirement.source})\z/i) } : "1"
      unfillable << "#{controller}##{action} :#{Regexp.last_match(1)} #{requirement.inspect}" if value.nil?
      value || "1"
    end
    route.verb.to_s.split("|").reject(&:empty?).map { |verb| [ verb, path, "#{controller}##{action}" ] }
  end.flatten(1).uniq

  it "fills every constrained parameter" do
    expect(unfillable).to be_empty, "add a sample matching: #{unfillable.join(', ')}"
  end

  # #1332 removed every route that pointed at no action. A new one is a URL
  # that looks like a feature and answers 404: remove the route, or add the
  # action.
  it "has no routes that point at no action" do
    expect(dead.uniq).to be_empty, "dead routes:\n#{dead.uniq.join("\n")}"
  end

  it "walks a real route table" do
    expect(routes.size).to be > 500
  end

  it "refuses every route outside the public list" do
    offenders = routes.filter_map do |verb, path, name|
      process(verb.downcase.to_sym, path)
      api = path.start_with?("/api/")
      refused = api ? response.status == 401 : response.redirect? && response.location == "http://www.example.com/login"
      next if refused

      "#{verb} #{path} (#{name}) answered #{response.status}#{" -> #{response.location}" if response.redirect?}"
    rescue ActionController::RoutingError, ActiveRecord::RecordNotFound, ActionController::UnknownFormat => e
      "#{verb} #{path} (#{name}) raised #{e.class} before any refusal"
    end

    expect(offenders).to be_empty,
      "#{offenders.size} route(s) reachable with no sign-in method configured:\n#{offenders.join("\n")}"
  end

  it "answers 401 to an API request with no token, never signing anyone in" do
    create(:user, :admin)
    get "/api/v1/ssp_documents"
    expect(response).to have_http_status(:unauthorized)
  end

  describe "the library follows SPARC_PUBLIC_CATALOGS" do
    library_reads.each do |path, label|
      it "sends a visitor to sign in for #{label} when sharing is off" do
        allow(SparcConfig).to receive(:public_catalogs?).and_return(false)
        get path
        expect(response).to redirect_to(login_path)
      end

      it "serves #{label} when sharing is on" do
        allow(SparcConfig).to receive(:public_catalogs?).and_return(true)
        get path
        expect(response).to have_http_status(:ok)
      end
    end
  end

  it "says on /login that sign-in is not set up" do
    get login_path
    expect(response).to have_http_status(:ok)
    expect(response.body).to include("Sign-in is not set up on this instance.")
  end
end
