# frozen_string_literal: true

# #1423 — detached Ed25519 signatures over SPARC's OSCAL exports.
#
# WHY. An export is trusted for what it says about people: a consumer that
# derives authority from `responsible-parties` (SPARC Horizon) treats an edit to
# an SSP as a privilege grant. TLS proves where a document came from only while
# it is in flight; once it sits in a folder, a cache or a ledger nothing tied
# its bytes to SPARC. Now each export can be verified at rest, before anything
# in it is believed.
#
# WHAT IS SIGNED (owner, 2026-12-03):
#   * the document's RFC 8785 canonical form (JsonCanonicalizer), so the
#     signature survives re-serialisation; its SHA-256 goes in an envelope;
#   * the envelope, itself canonicalised, binds that digest to the document's
#     OSCAL uuid and type, the key id and the time of signing.
#   The OSCAL document is unchanged: the signature is detached, served at
#   `…/export/signature`.
#
# THE KEY. `SPARC_EXPORT_SIGNING_KEY`: an Ed25519 private key, PEM, or the
# base64 of its raw 32-byte seed. `SPARC_EXPORT_SIGNING_KEY_NEXT` (optional)
# is the key that will replace it; its public half is published ahead of the
# change, so consumers can pin it before it signs anything. Both public keys
# are listed by `GET /api/v1/federation/identity`.
#   * No key configured: exports are unsigned, the signature endpoint answers
#     404, and a warning is logged at boot.
#   * A key configured but unusable: exports are refused rather than served
#     unsigned (a consumer that expects a signature must never get none).
#
# NIST 800-53: SC-13 (cryptographic protection), SI-7 (integrity of the
# exported information), SC-12 (key establishment: published, pinnable keys,
# announced rotation), AU-10 (non-repudiation of what SPARC exported).
class ExportSigner
  class SigningError < StandardError; end

  ALG = "Ed25519".freeze
  CANONICALIZATION = "RFC8785".freeze
  KEY_ENV = "SPARC_EXPORT_SIGNING_KEY".freeze
  NEXT_KEY_ENV = "SPARC_EXPORT_SIGNING_KEY_NEXT".freeze

  class << self
    def configured? = ENV[KEY_ENV].to_s.strip.present?

    # The public keys a consumer may pin: the current one and, when set, the
    # next. Empty when signing is not configured. An unusable key is listed
    # nowhere (it signs nothing) and is reported at boot.
    def published_keys
      [ [ KEY_ENV, "current" ], [ NEXT_KEY_ENV, "next" ] ].filter_map do |env, status|
        key = begin
          parse_key(ENV[env], env: env)
        rescue SigningError
          nil
        end
        next unless key

        { key_id: key_id(key), alg: ALG, status: status,
          public_key: Base64.strict_encode64(key.raw_public_key) }
      end
    end

    # The envelope for an export: canonical digest, identity, signature.
    # document_json: the exported OSCAL JSON string.
    def sign(document_json, document_type:)
      key = current_key
      document = JSON.parse(document_json)
      envelope = {
        "alg" => ALG,
        "canonicalization" => CANONICALIZATION,
        "document_sha256" => Digest::SHA256.hexdigest(JsonCanonicalizer.canonicalize(document)),
        "document_type" => document_type,
        "document_uuid" => document.values.first.is_a?(Hash) ? document.values.first["uuid"] : nil,
        "key_id" => key_id(key),
        "signed_at" => Time.current.utc.iso8601
      }
      signature = key.sign(nil, JsonCanonicalizer.canonicalize(envelope))
      envelope.merge("signature" => Base64.strict_encode64(signature))
    rescue JSON::ParserError, JsonCanonicalizer::Error, OpenSSL::PKey::PKeyError => e
      raise SigningError, "could not sign the export: #{e.class}"
    end

    # The check a consumer makes. Public so SPARC's own specs (and anyone
    # reading this) verify exactly the way a consumer must:
    #   1. the envelope's signature verifies with the pinned public key;
    #   2. the document's canonical SHA-256 equals the envelope's digest.
    def verify(envelope, document_json, public_key_base64)
      public_key = OpenSSL::PKey.new_raw_public_key("ED25519", Base64.strict_decode64(public_key_base64))
      signed = envelope.except("signature")
      return false unless public_key.verify(nil, Base64.strict_decode64(envelope["signature"].to_s),
                                            JsonCanonicalizer.canonicalize(signed))

      digest = Digest::SHA256.hexdigest(JsonCanonicalizer.canonicalize(JSON.parse(document_json)))
      ActiveSupport::SecurityUtils.secure_compare(digest, envelope["document_sha256"].to_s)
    rescue ArgumentError, JSON::ParserError, OpenSSL::PKey::PKeyError
      false
    end

    # Boot check: nil when signing is ready or deliberately off, otherwise the
    # problem, for the log.
    def configuration_problem
      return nil unless configured?

      current_key
      nil
    rescue SigningError => e
      e.message
    end

    def current_key
      key = parse_key(ENV[KEY_ENV], env: KEY_ENV) || raise(SigningError, "#{KEY_ENV} is not set")
      begin
        key.raw_private_key
      rescue OpenSSL::PKey::PKeyError
        raise SigningError, "#{KEY_ENV} must be a private key"
      end

      key
    end

    # A stable, short identifier a consumer can pin and a log can name:
    # the first 16 bytes of the SHA-256 of the raw public key, in hex.
    def key_id(key)
      "sparc-ed25519-#{Digest::SHA256.hexdigest(key.raw_public_key)[0, 32]}"
    end

    private

    # PEM (private, or public for the next key), or the base64 of a 32-byte
    # private seed.
    def parse_key(value, env:)
      text = value.to_s.strip
      return nil if text.empty?

      key = if text.include?("BEGIN")
              OpenSSL::PKey.read(text)
      else
              OpenSSL::PKey.new_raw_private_key("ED25519", Base64.strict_decode64(text))
      end
      raise SigningError, "#{env} must be an Ed25519 key" unless key.oid == "ED25519"

      key
    rescue ArgumentError, OpenSSL::PKey::PKeyError
      raise SigningError, "#{env} is not a readable Ed25519 key (PEM, or base64 of the 32-byte seed)"
    end
  end
end
