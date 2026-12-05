# Export signatures (#1423)

SPARC can sign the OSCAL documents it exports, so a consumer can verify a
document **at rest** — in a folder, a cache or a ledger — before it trusts
anything the document says. This matters most for documents that carry
authority: an SSP's `responsible-parties` say who holds which role, so an
edited SSP is a privilege grant.

The signature is **detached**: the OSCAL document is unchanged.

```
GET /api/v1/ssp_documents/:id/export/signature
GET /api/v1/sap_documents/:id/export/signature
GET /api/v1/sar_documents/:id/export/signature
GET /api/v1/poam_documents/:id/export/signature
GET /api/v1/cdef_documents/:id/export/signature
GET /api/v1/control_mappings/:id/export/signature
```

Each covers what `GET …/export?format=oscal` (validated, the default) returns.
Access is the same as the export's. When signing is on, that export response
carries `Link: <…/export/signature>; rel="signature"`.

## The signature

```json
{
  "alg": "Ed25519",
  "canonicalization": "RFC8785",
  "document_sha256": "9f2c…",
  "document_type": "system security plan",
  "document_uuid": "5b0e…",
  "key_id": "sparc-ed25519-3a91…",
  "signed_at": "2026-12-03T18:00:00Z",
  "signature": "base64…"
}
```

| Field | Meaning |
|---|---|
| `document_sha256` | SHA-256 (hex) of the document's [RFC 8785](https://www.rfc-editor.org/rfc/rfc8785) canonical form, so it survives re-serialisation |
| `document_uuid` | The OSCAL document's top-level `uuid` |
| `key_id` | Which published key signed it |
| `signature` | Ed25519 signature (base64) over the RFC 8785 form of **every other field** of this object |

## Verifying

1. Fetch the public keys from `GET /api/v1/federation/identity`
   (`data.export_signing_keys`) and pin them. `status: "current"` signs today;
   `status: "next"`, when listed, is the key that will replace it.
2. Take the signature object, remove `signature`, canonicalise the rest with
   RFC 8785, and verify `signature` over those bytes with the pinned key named
   by `key_id`.
3. Canonicalise the document with RFC 8785, hash it with SHA-256, and compare
   with `document_sha256`.

Refuse the document if either check fails. A conditional GET (`304`) does not
change this: the signature covers the content, so a cached document verifies
against its cached signature.

## Responses

| Status | When |
|---|---|
| `200` | The signature object |
| `404` | This instance does not sign its exports (`SPARC_EXPORT_SIGNING_KEY` unset) |
| `422` | The document does not conform to the OSCAL schema, so it is not signed |
| `503` | Signing is configured but failed; the export itself is refused too, rather than served unsigned |

## Configuration

`SPARC_EXPORT_SIGNING_KEY` (and optionally `SPARC_EXPORT_SIGNING_KEY_NEXT`):
see [ENVIRONMENT_VARIABLES.md](../../ENVIRONMENT_VARIABLES.md#export-signing).
