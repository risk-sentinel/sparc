# frozen_string_literal: true

require "rails_helper"

# #1421 — an SSP names the people who hold its roles (responsible-parties),
# from the boundary's personnel roster.
# #1422 — each person party carries its OIDC identity as `external-ids` and is
# the same party (the user's uuid) in every SSP.
RSpec.describe "SSP export: responsible parties from the roster (#1421, #1422)" do
  let(:issuer) { "https://idp.example.gov/oauth2/default" }
  let(:boundary) { create(:authorization_boundary) }
  let(:ssp) { create(:ssp_document, authorization_boundary: boundary) }

  before { allow(SparcConfig).to receive(:oidc_issuer_url).and_return(issuer) }

  def metadata_for(doc = ssp)
    JSON.parse(OscalSspExportService.new(doc.reload).export_unvalidated).dig("system-security-plan", "metadata")
  end

  def holders(md, role_id)
    Array(md["responsible-parties"]).find { |rp| rp["role-id"] == role_id }&.fetch("party-uuids")
  end

  def party(md, uuid) = Array(md["parties"]).find { |p| p["uuid"] == uuid }

  def membership(role, user: nil, name: nil, email: nil)
    AuthorizationBoundaryMembership.create!(authorization_boundary: boundary, role: role, user: user,
                                            user_name: name || user&.display_label, user_email: email || user&.email)
  end

  it "assigns a roster member with an account to their role, as a person party with the user's uuid" do
    owner = create(:user, first_name: "Pat", last_name: "Owner")
    membership("system_owner", user: owner)

    md = metadata_for
    expect(holders(md, "system-owner")).to eq([ owner.uuid ])
    expect(party(md, owner.uuid)).to include("type" => "person", "email-addresses" => [ owner.email ])
  end

  it "maps SPARC's roles to NIST's ids and declares an organization-defined role for the rest" do
    membership("isso", user: create(:user))
    membership("authorizing_official", user: create(:user))
    membership("ciso", user: create(:user))

    md = metadata_for
    expect(holders(md, "information-system-security-officer")).to be_present
    expect(holders(md, "authorizing-official")).to be_present
    expect(md["roles"].map { |r| r["id"] }).to include("ciso")
    md["responsible-parties"].each do |rp|
      expect(md["roles"].map { |r| r["id"] }).to include(rp["role-id"])
      rp["party-uuids"].each { |uuid| expect(party(md, uuid)).to be_present }
    end
  end

  it "includes roles assigned by an administrator, not only boundary memberships" do
    user = create(:user)
    role = Role.find_or_create_by!(name: "isso") { |r| r.display_name = "ISSO"; r.scope = "authorization_boundary"; r.permissions = {} }
    UserRole.create!(user: user, role: role, authorization_boundary: boundary)

    expect(holders(metadata_for, "information-system-security-officer")).to eq([ user.uuid ])
  end

  it "leaves out access-only roles (View Only, Team Member) and permission-only roles" do
    membership("view_only", user: create(:user))
    membership("project_member", user: create(:user))
    perm = Role.find_or_create_by!(name: "sparc_sme") { |r| r.display_name = "SME"; r.scope = "authorization_boundary"; r.permissions = {} }
    UserRole.create!(user: create(:user), role: perm, authorization_boundary: boundary)

    md = metadata_for
    expect(md["responsible-parties"]).to be_nil
    expect(Array(md["parties"]).map { |p| p["type"] }).not_to include("person")
  end

  it "exports a roster entry with no account under a stable derived uuid" do
    membership("system_owner", name: "Dana Contractor", email: "dana@example.gov")

    first = holders(metadata_for, "system-owner")
    expect(first.size).to eq(1)
    expect(holders(metadata_for, "system-owner")).to eq(first)
    expect(party(metadata_for, first.first)).to include("name" => "Dana Contractor", "email-addresses" => [ "dana@example.gov" ])
    expect(party(metadata_for, first.first)).not_to have_key("external-ids")
  end

  it "adds nothing for a boundary with an empty roster" do
    md = metadata_for
    expect(md["responsible-parties"]).to be_nil
    expect(Array(md["parties"]).map { |p| p["type"] }.uniq).to eq([ "organization" ])
  end

  it "keeps an imported SSP's own assignments and adds the roster's to them" do
    ssp.update!(metadata_extra: {
      "parties" => [ { "uuid" => "11111111-1111-4111-8111-111111111111", "type" => "person", "name" => "Imported Owner" } ],
      "responsible-parties" => [ { "role-id" => "system-owner", "party-uuids" => [ "11111111-1111-4111-8111-111111111111" ] } ]
    })
    owner = create(:user)
    membership("system_owner", user: owner)

    expect(holders(metadata_for, "system-owner")).to eq([ "11111111-1111-4111-8111-111111111111", owner.uuid ])
  end

  it "is the same party, with the same uuid, in the SSPs of two boundaries" do
    person = create(:user)
    other_boundary = create(:authorization_boundary)
    other_ssp = create(:ssp_document, authorization_boundary: other_boundary)
    membership("system_owner", user: person)
    AuthorizationBoundaryMembership.create!(authorization_boundary: other_boundary, role: "isso", user: person,
                                            user_name: person.display_label, user_email: person.email)

    expect(holders(metadata_for(ssp), "system-owner")).to eq([ person.uuid ])
    expect(holders(metadata_for(other_ssp), "information-system-security-officer")).to eq([ person.uuid ])
  end

  describe "OIDC identity as external-ids (#1422)" do
    let(:person) { create(:user) }

    before { membership("system_owner", user: person) }

    it "carries the issuer as scheme and the subject as id" do
      Identity.create!(user: person, provider: "oidc", uid: "00u1abcd")

      expect(party(metadata_for, person.uuid)["external-ids"]).to eq([ { "scheme" => issuer, "id" => "00u1abcd" } ])
    end

    it "leaves out GitHub and GitLab identities" do
      Identity.create!(user: person, provider: "github", uid: "12345")
      Identity.create!(user: person, provider: "gitlab", uid: "67890")

      expect(party(metadata_for, person.uuid)).not_to have_key("external-ids")
    end

    it "adds none for a user with no identity, and still exports the party" do
      expect(party(metadata_for, person.uuid)).to be_present
      expect(party(metadata_for, person.uuid)).not_to have_key("external-ids")
    end

    it "adds none when no OIDC issuer is configured" do
      allow(SparcConfig).to receive(:oidc_issuer_url).and_return(nil)
      Identity.create!(user: person, provider: "oidc", uid: "00u1abcd")

      expect(party(metadata_for, person.uuid)).not_to have_key("external-ids")
    end
  end

  it "exports a schema-valid SSP with people, roles and identities" do
    person = create(:user)
    Identity.create!(user: person, provider: "oidc", uid: "00u1abcd")
    membership("system_owner", user: person)
    membership("assessor", name: "Third Party", email: "3pao@example.gov")
    create(:ssp_control, ssp_document: ssp, control_id: "ac-2") # the schema requires one

    data = JSON.parse(OscalSspExportService.new(ssp.reload).export_unvalidated)
    expect(OscalSchemaValidationService.validate(:ssp, data, version: "1.2.3").errors).to be_empty
  end
end
