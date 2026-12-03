# frozen_string_literal: true

# #1421 / #1422 — the people who hold an RMF role on an SSP's boundary, as OSCAL
# `metadata.parties` and `metadata.responsible-parties`.
#
# WHY. An SSP built in SPARC declared its roles (system owner, AO, ISSO, ...)
# and named no one in them: responsible-parties came only from an OSCAL import.
# A consumer that authorizes by role binding (SPARC Horizon) got nothing.
#
# SOURCE (owner, 2026-12-03): the boundary's personnel roster, from both ways
# people are added to it: boundary memberships and admin-assigned roles. Only
# roles in the boundary-membership vocabulary count; a permission-only role
# from the Role catalog says what someone may do in SPARC, not what they are
# answerable for. Access-only roles (`view_only`, `project_member`) are left
# out, by the same rule the role picker applies (OscalRole.responsibility_bearing?):
# "responsible for this system: read-only access" is not a claim.
#
# IDENTITY (#1422). A roster person with a SPARC account is the party whose
# uuid is the account's immutable `users.uuid`, so the same person is the same
# party in every SSP. Each of their OIDC identities becomes an `external-ids`
# entry (scheme: the configured issuer, id: the subject), which lets a consumer
# that signs users in against the same IdP join a party to a caller. GitHub and
# GitLab identities are not subjects of the agency IdP and are left out. A
# roster entry with no account gets a stable derived uuid and no external-ids.
#
# NIST 800-53: PL-2 (the SSP names who is responsible), PS-9 (position
# descriptions), IA-4 (identifiers: one stable identifier per person).
class SspRosterParties
  # Identity#provider as the OIDC sign-in records it (OmniauthCallbacksController).
  OIDC_PROVIDER = "oidc".freeze

  Result = Struct.new(:roles, :parties, :responsible_parties, keyword_init: true) do
    def empty? = responsible_parties.empty?
  end

  def initialize(ssp, version:)
    @ssp = ssp
    @boundary = ssp.authorization_boundary
    @version = version
  end

  def call
    return Result.new(roles: [], parties: [], responsible_parties: []) if @boundary.nil?

    roles = {}
    parties = {}
    holders = Hash.new { |h, k| h[k] = [] }

    roster_rows.each do |membership_role, user, name, email|
      next unless OscalRole.responsibility_bearing?(membership_role)

      party = party_for(user, name, email)
      next if party.nil?

      role = OscalRole.from_membership_role(membership_role, @version)
      roles[role["id"]] ||= role
      parties[party["uuid"]] ||= party
      holders[role["id"]] << party["uuid"]
    end

    Result.new(
      roles: roles.values,
      parties: parties.values,
      responsible_parties: holders.sort.map { |role_id, uuids| { "role-id" => role_id, "party-uuids" => uuids.uniq } }
    )
  end

  private

  # [membership_role, user_or_nil, name, email] for every roster entry, in a
  # stable order so repeated exports of an unchanged roster are identical.
  def roster_rows
    vocabulary = AuthorizationBoundaryMembership.acceptable_roles
    memberships = @boundary.authorization_boundary_memberships.includes(user: :identities)
                           .order(:role, :user_name, :id)
                           .map { |m| [ m.role.to_s, m.user, m.user_name, m.user_email ] }
    assigned = @boundary.user_roles.includes(:role, user: :identities).order(:id).filter_map do |ur|
      name = ur.role&.name.to_s
      [ name, ur.user, nil, nil ] if vocabulary.include?(name)
    end
    memberships + assigned
  end

  def party_for(user, name, email)
    if user
      return {
        "uuid" => user.uuid,
        "type" => "person",
        "name" => user.display_label,
        "email-addresses" => [ user.email ].compact_blank.presence,
        "external-ids" => external_ids_for(user).presence
      }.compact
    end

    label = name.presence || email.presence
    return nil if label.blank?

    key = email.present? ? "email:#{email.to_s.downcase.strip}" : "name:#{name.to_s.strip}"
    {
      "uuid" => OscalUuidService.derived(@boundary.uuid, "roster-person", key),
      "type" => "person",
      "name" => label,
      "email-addresses" => [ email ].compact_blank.presence
    }.compact
  end

  # #1422 — OIDC subjects only, keyed by the issuer exactly as configured.
  def external_ids_for(user)
    issuer = SparcConfig.oidc_issuer_url.presence
    return [] if issuer.nil?

    user.identities.select { |i| i.provider == OIDC_PROVIDER && i.uid.present? }
        .sort_by(&:uid)
        .map { |i| { "scheme" => issuer, "id" => i.uid } }
  end
end
