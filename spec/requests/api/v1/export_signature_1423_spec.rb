# frozen_string_literal: true

require "rails_helper"

# #1423 — OSCAL exports carry a detached Ed25519 signature a consumer can
# verify at rest, before it trusts anything the document says.
RSpec.describe "Signed OSCAL exports (#1423)", type: :request do
  let(:key) { OpenSSL::PKey.generate_key("ED25519") }
  let(:other_key) { OpenSSL::PKey.generate_key("ED25519") }
  let(:public_key) { Base64.strict_encode64(key.raw_public_key) }

  let(:admin) { create(:user, :admin) }
  let(:headers) { bearer_for(admin) }
  let(:boundary) { create(:authorization_boundary) }
  # Documents that pass the VALIDATED export, as #1181's spec builds them: a
  # signature over a refused export would prove nothing.
  let!(:catalog_control) do
    family = create(:control_family, control_catalog: create(:control_catalog), code: "AC")
    create(:catalog_control, control_family: family, control_id: "ac-2")
  end
  let(:ssp) do
    create(:ssp_document, :enriched, authorization_boundary: boundary).tap do |doc|
      create(:ssp_control, ssp_document: doc, control_id: "ac-2")
    end
  end

  def bearer_for(user)
    { "Authorization" => "Bearer #{ApiToken.generate!(user: user, name: SecureRandom.hex(4)).plaintext_token}" }
  end

  def with_key(value, next_value: nil)
    saved = ENV.values_at(ExportSigner::KEY_ENV, ExportSigner::NEXT_KEY_ENV)
    ENV[ExportSigner::KEY_ENV] = value
    ENV[ExportSigner::NEXT_KEY_ENV] = next_value
    yield
  ensure
    ENV[ExportSigner::KEY_ENV], ENV[ExportSigner::NEXT_KEY_ENV] = saved
  end

  def export_and_signature(doc = ssp, kind = "ssp_documents")
    get "/api/v1/#{kind}/#{doc.slug}/export?format=oscal", headers: headers
    expect(response).to have_http_status(:ok), "export: #{response.status} #{response.body.first(300)}"
    document = response.body
    link = response.headers["Link"]
    get "/api/v1/#{kind}/#{doc.slug}/export/signature", headers: headers
    [ document, JSON.parse(response.body), link ]
  end

  around { |ex| with_key(key.private_to_pem) { ex.run } }

  it "signs the export, and the signature verifies against the published key" do
    document, envelope, link = export_and_signature

    expect(link).to eq(%(</api/v1/ssp_documents/#{ssp.slug}/export/signature>; rel="signature"))
    expect(envelope).to include("alg" => "Ed25519", "canonicalization" => "RFC8785",
                                "document_uuid" => JSON.parse(document).dig("system-security-plan", "uuid"),
                                "key_id" => ExportSigner.key_id(key))
    expect(ExportSigner.verify(envelope, document, public_key)).to be(true)
  end

  it "still verifies after the document is re-serialised (pretty-printed, keys reordered)" do
    document, envelope, = export_and_signature
    reshaped = JSON.pretty_generate(JSON.parse(document).transform_values { |v| v.to_a.reverse.to_h })

    expect(ExportSigner.verify(envelope, reshaped, public_key)).to be(true)
  end

  it "fails when one character of the document changes" do
    document, envelope, = export_and_signature
    tampered = document.sub(ssp.name, "#{ssp.name}x")

    expect(ExportSigner.verify(envelope, tampered, public_key)).to be(false)
  end

  it "fails when someone adds themselves to responsible-parties" do
    document, envelope, = export_and_signature
    data = JSON.parse(document)
    data["system-security-plan"]["metadata"]["responsible-parties"] =
      [ { "role-id" => "system-owner", "party-uuids" => [ SecureRandom.uuid ] } ]

    expect(ExportSigner.verify(envelope, data.to_json, public_key)).to be(false)
  end

  it "fails when the envelope's own fields are altered" do
    document, envelope, = export_and_signature

    expect(ExportSigner.verify(envelope.merge("document_uuid" => SecureRandom.uuid), document, public_key)).to be(false)
  end

  it "fails against another key" do
    document, envelope, = export_and_signature

    expect(ExportSigner.verify(envelope, document, Base64.strict_encode64(other_key.raw_public_key))).to be(false)
  end

  it "validates a cached document after a 304: the signature covers the content, not the response" do
    get "/api/v1/ssp_documents/#{ssp.slug}/export?format=oscal", headers: headers
    document = response.body
    etag = response.headers["ETag"]
    get "/api/v1/ssp_documents/#{ssp.slug}/export/signature", headers: headers
    envelope = JSON.parse(response.body)
    get "/api/v1/ssp_documents/#{ssp.slug}/export?format=oscal", headers: headers.merge("If-None-Match" => etag)

    expect(response).to have_http_status(:not_modified)
    expect(ExportSigner.verify(envelope, document, public_key)).to be(true)
  end

  it "signs every exportable document type" do
    sap = create(:sap_document, authorization_boundary: boundary)
    create(:sap_control, sap_document: sap, control_id: "ac-2")
    sar = create(:sar_document, authorization_boundary: boundary, assessment_end: Time.zone.parse("2026-01-31T00:00:00Z"))
    poam = create(:poam_document, authorization_boundary: boundary)
    create(:poam_item, poam_document: poam)
    { "sap_documents" => sap, "sar_documents" => sar, "poam_documents" => poam }.each do |kind, doc|
      get "/api/v1/#{kind}/#{doc.slug}/export/signature", headers: headers
      expect(response).to have_http_status(:ok), "#{kind}: #{response.status} #{response.body.first(300)}"

      envelope = JSON.parse(response.body)
      get "/api/v1/#{kind}/#{doc.slug}/export?format=oscal", headers: headers
      expect(response).to have_http_status(:ok)
      expect(ExportSigner.verify(envelope, response.body, public_key)).to be(true), kind
    end
  end

  it "publishes the current and next public keys for pinning" do
    with_key(key.private_to_pem, next_value: other_key.public_to_pem) do
      get "/api/v1/federation/identity", headers: headers
    end
    keys = JSON.parse(response.body).dig("data", "export_signing_keys")

    expect(keys).to contain_exactly(
      { "key_id" => ExportSigner.key_id(key), "alg" => "Ed25519", "status" => "current", "public_key" => public_key },
      { "key_id" => ExportSigner.key_id(other_key), "alg" => "Ed25519", "status" => "next",
        "public_key" => Base64.strict_encode64(other_key.raw_public_key) }
    )
  end

  it "accepts the key as the base64 of its 32-byte seed" do
    with_key(Base64.strict_encode64(key.raw_private_key)) do
      document, envelope, = export_and_signature
      expect(ExportSigner.verify(envelope, document, public_key)).to be(true)
    end
  end

  context "when no key is configured" do
    around { |ex| with_key(nil) { ex.run } }

    it "serves the export unsigned, with no signature link, and the signature endpoint answers 404" do
      get "/api/v1/ssp_documents/#{ssp.slug}/export?format=oscal", headers: headers
      expect(response).to have_http_status(:ok)
      expect(response.headers["Link"]).to be_nil

      get "/api/v1/ssp_documents/#{ssp.slug}/export/signature", headers: headers
      expect(response).to have_http_status(:not_found)
      expect(JSON.parse(response.body)["error"]).to include("does not sign")
    end

    it "publishes no keys" do
      get "/api/v1/federation/identity", headers: headers
      expect(JSON.parse(response.body).dig("data", "export_signing_keys")).to eq([])
    end
  end

  context "when the configured key cannot sign" do
    around { |ex| with_key("not a key") { ex.run } }

    it "refuses the export rather than serving it unsigned" do
      get "/api/v1/ssp_documents/#{ssp.slug}/export?format=oscal", headers: headers
      expect(response).to have_http_status(:service_unavailable)
      expect(response.body).not_to include("system-security-plan")

      get "/api/v1/ssp_documents/#{ssp.slug}/export/signature", headers: headers
      expect(response).to have_http_status(:service_unavailable)
    end

    it "refuses a public key in place of the private one" do
      with_key(key.public_to_pem) do
        get "/api/v1/ssp_documents/#{ssp.slug}/export?format=oscal", headers: headers
        expect(response).to have_http_status(:service_unavailable)
      end
    end
  end

  it "requires the same read access as the export" do
    get "/api/v1/ssp_documents/#{ssp.slug}/export/signature", headers: bearer_for(create(:user))
    expect(response.status).to be_in([ 403, 404 ])
  end
end
