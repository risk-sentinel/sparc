# frozen_string_literal: true

# #1327 — every spec runs on an instance with a sign-in method configured, the
# shape every real deployment has, so authorization is exercised everywhere and
# not only in the files that ask for it.
#
# Before this the test environment configured no method at all: on CI (no .env)
# every spec that did not stub `SparcConfig.any_auth_enabled?` ran in the open
# mode #1327 removed, while a developer's .env usually turned local login on, so
# the same spec could see two different instances.
#
# Set unconditionally, not `||=`, so a developer's .env cannot change it. A spec
# that needs a different posture sets the variable itself and restores it.
ENV["SPARC_ENABLE_LOCAL_LOGIN"] = "true"

# The posture #1327 is about: every sign-in method off. Set through the
# environment SparcConfig reads, not by stubbing `any_auth_enabled?`, so the
# instance under test is the one an operator would get.
module SignInPosture
  # Switches are forced to "false"; credentials and requirements are removed,
  # because either can turn a method on by inference (#785, #1082).
  SWITCHES = %w[SPARC_ENABLE_LOCAL_LOGIN SPARC_ENABLE_OIDC SPARC_ENABLE_LDAP
                SPARC_FIDO2_ENABLED SPARC_ENABLE_PIV].freeze
  CLEARED  = %w[SPARC_OIDC_CLIENT_ID SPARC_LDAP_HOST SPARC_GITHUB_CLIENT_ID
                SPARC_GITLAB_CLIENT_ID SPARC_REQUIRE_AUTH_METHODS SPARC_REQUIRE_FIDO2].freeze
end

RSpec.shared_context "no sign-in method configured" do
  around do |example|
    keys  = SignInPosture::SWITCHES + SignInPosture::CLEARED
    saved = keys.index_with { |k| ENV[k] }
    SignInPosture::SWITCHES.each { |k| ENV[k] = "false" }
    SignInPosture::CLEARED.each { |k| ENV.delete(k) }
    example.run
  ensure
    saved.each { |k, v| v.nil? ? ENV.delete(k) : ENV[k] = v }
  end

  # An enclosing group may stub the answer or a switch (222 files stub
  # any_auth_enabled? to true); the real configuration must answer here.
  before do
    %i[any_auth_enabled? enable_local_login? enable_oidc? enable_ldap? github_enabled?
       gitlab_enabled? fido2_enabled? enable_piv?].each do |m|
      allow(SparcConfig).to receive(m).and_call_original
    end
  end

  it "really has no sign-in method configured" do
    expect(SparcConfig.any_auth_enabled?).to be(false)
  end
end
