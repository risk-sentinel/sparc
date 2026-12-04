"""Tests for signed OSCAL exports (#1423), against a deployed image.

`GET /api/v1/<documents>/:id/export/signature` is a detached Ed25519 signature
over the RFC 8785 canonical form of what `…/export?format=oscal` returns. The
public keys are published at `/api/v1/federation/identity`.

This suite verifies signatures the way an outside consumer must: with its OWN
canonicaliser and its OWN Ed25519 verifier (the RFC 8032 reference algorithm,
below), never SPARC's Ruby code. A signature that only SPARC can verify would
prove nothing about interoperability.

Two postures, read from the target rather than assumed:
  * signing configured (federation identity lists a `current` key): every
    export type's signature verifies, and a tampered document does not;
  * not configured: the signature endpoint answers 404 and exports carry no
    signature link.

Read-only: nothing created, nothing to clean up.
"""

from __future__ import annotations

import base64
import hashlib
import json
import math
from typing import Any

import httpx
import pytest

pytestmark = [pytest.mark.federation, pytest.mark.phase2]

IDENTITY = "/api/v1/federation/identity"
TYPES = [
    ("/api/v1/ssp_documents", "system-security-plan"),
    ("/api/v1/sap_documents", "assessment-plan"),
    ("/api/v1/sar_documents", "assessment-results"),
    ("/api/v1/poam_documents", "plan-of-action-and-milestones"),
    ("/api/v1/cdef_documents", "component-definition"),
    ("/api/v1/control_mappings", "mapping-collection"),
]


# ── RFC 8785 (JCS), independently of SPARC ────────────────────────────────


def _jcs_number(value: float | int) -> str:
    if isinstance(value, bool):
        raise TypeError("bool is not a number")
    if isinstance(value, int) and abs(value) <= 2**53:
        return str(value)
    f = float(value)
    if math.isnan(f) or math.isinf(f):
        raise ValueError("NaN/Infinity are not JSON")
    if f == 0:
        return "0"
    r = repr(f)  # shortest round-trip digits, as ECMAScript uses
    mantissa, _, exp = r.partition("e")
    sign = "-" if mantissa.startswith("-") else ""
    mantissa = mantissa.lstrip("-")
    int_part, _, frac = mantissa.partition(".")
    frac = "" if frac == "0" else frac
    all_digits = int_part + frac
    digits = all_digits.lstrip("0")
    leading_zeros = len(all_digits) - len(digits)
    point = len(int_part) + (int(exp) if exp else 0) - leading_zeros
    digits = digits.rstrip("0") or "0"
    k, n = len(digits), point
    if k <= n <= 21:
        text = digits + "0" * (n - k)
    elif 0 < n <= 21:
        text = digits[:n] + "." + digits[n:]
    elif -6 < n <= 0:
        text = "0." + "0" * -n + digits
    else:
        e = n - 1
        mant = digits if k == 1 else digits[0] + "." + digits[1:]
        text = mant + ("e-" if e < 0 else "e+") + str(abs(e))
    return sign + text


def _jcs_string(s: str) -> str:
    out = ['"']
    for ch in s:
        o = ord(ch)
        if ch in '"\\':
            out.append("\\" + ch)
        elif ch in "\b\t\n\f\r":
            out.append({"\b": "\\b", "\t": "\\t", "\n": "\\n", "\f": "\\f", "\r": "\\r"}[ch])
        elif o < 0x20:
            out.append(f"\\u{o:04x}")
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def jcs(value: Any) -> bytes:
    def enc(v: Any) -> str:
        if isinstance(v, dict):
            keys = sorted(v, key=lambda k: k.encode("utf-16-be"))
            return "{" + ",".join(_jcs_string(k) + ":" + enc(v[k]) for k in keys) + "}"
        if isinstance(v, list):
            return "[" + ",".join(enc(i) for i in v) + "]"
        if isinstance(v, str):
            return _jcs_string(v)
        if v is True:
            return "true"
        if v is False:
            return "false"
        if v is None:
            return "null"
        return _jcs_number(v)

    return enc(value).encode("utf-8")


# ── Ed25519 verification: RFC 8032 section 6 reference algorithm ─────────

_P = 2**255 - 19
_L = 2**252 + 27742317777372353535851937790883648493
_D = -121665 * pow(121666, _P - 2, _P) % _P
_I = pow(2, (_P - 1) // 4, _P)


def _xrecover(y: int) -> int:
    xx = (y * y - 1) * pow(_D * y * y + 1, _P - 2, _P)
    x = pow(xx, (_P + 3) // 8, _P)
    if (x * x - xx) % _P != 0:
        x = (x * _I) % _P
    if x % 2 != 0:
        x = _P - x
    return x


_B = (_xrecover(4 * pow(5, _P - 2, _P) % _P), 4 * pow(5, _P - 2, _P) % _P)


def _add(p: tuple[int, int], q: tuple[int, int]) -> tuple[int, int]:
    (x1, y1), (x2, y2) = p, q
    t = _D * x1 * x2 * y1 * y2
    return ((x1 * y2 + x2 * y1) * pow(1 + t, _P - 2, _P) % _P,
            (y1 * y2 + x1 * x2) * pow(1 - t, _P - 2, _P) % _P)


def _mul(p: tuple[int, int], e: int) -> tuple[int, int]:
    q = (0, 1)
    while e:
        if e & 1:
            q = _add(q, p)
        p = _add(p, p)
        e >>= 1
    return q


def _decode_point(b: bytes) -> tuple[int, int]:
    y = int.from_bytes(b, "little") & ((1 << 255) - 1)
    x = _xrecover(y)
    if (x & 1) != (b[31] >> 7):
        x = _P - x
    point = (x, y)
    if (-x * x + y * y - 1 - _D * x * x * y * y) % _P != 0:
        raise ValueError("not on the curve")
    return point


def ed25519_verify(public_key: bytes, message: bytes, signature: bytes) -> bool:
    if len(signature) != 64 or len(public_key) != 32:
        return False
    try:
        a = _decode_point(public_key)
        r = _decode_point(signature[:32])
    except ValueError:
        return False
    s = int.from_bytes(signature[32:], "little")
    if s >= _L:
        return False
    h = int.from_bytes(hashlib.sha512(signature[:32] + public_key + message).digest(), "little")
    return _mul(_B, s) == _add(r, _mul(a, h))


def verify(envelope: dict[str, Any], document: Any, keys: dict[str, bytes]) -> bool:
    key = keys.get(envelope.get("key_id", ""))
    if key is None:
        return False
    signed = {k: v for k, v in envelope.items() if k != "signature"}
    if not ed25519_verify(key, jcs(signed), base64.b64decode(envelope["signature"])):
        return False
    return hashlib.sha256(jcs(document)).hexdigest() == envelope["document_sha256"]


# ── Tests ─────────────────────────────────────────────────────────────────


def test_canonicaliser_matches_rfc_8785_vector() -> None:
    """The verifier's own JCS reproduces the RFC's example before it is trusted."""
    source = ('{"numbers": [333333333.33333329, 1E30, 4.50, 2e-3, 0.000000000000000000000000001], '
              '"literals": [null, true, false]}')
    assert jcs(json.loads(source)) == (
        b'{"literals":[null,true,false],"numbers":[333333333.3333333,1e+30,4.5,0.002,1e-27]}'
    )


@pytest.fixture(scope="module")
def published_keys(admin_client: httpx.Client) -> dict[str, bytes]:
    response = admin_client.get(IDENTITY)
    assert response.status_code == 200, response.text
    keys = response.json()["data"].get("export_signing_keys")
    assert isinstance(keys, list), "identity must list export_signing_keys (possibly empty)"
    for key in keys:
        assert key["alg"] == "Ed25519" and key["status"] in ("current", "next"), key
    return {k["key_id"]: base64.b64decode(k["public_key"]) for k in keys}


def _first(admin_client: httpx.Client, path: str) -> dict[str, Any] | None:
    rows = admin_client.get(path, params={"items": 1}).json().get("data") or []
    return rows[0] if rows else None


@pytest.mark.parametrize(("path", "root"), TYPES)
def test_signature_posture(admin_client: httpx.Client, published_keys: dict[str, bytes],
                           path: str, root: str) -> None:
    doc = _first(admin_client, path)
    if doc is None:
        pytest.skip(f"no record at {path} on this instance")
    base = f"{path}/{doc.get('slug') or doc['id']}/export"
    export = admin_client.get(base, params={"format": "oscal"})
    if export.status_code == 422:
        pytest.skip(f"{path}: this record does not pass the validated export, so it is not signed")
    assert export.status_code == 200, export.text[:300]
    signature = admin_client.get(f"{base}/signature")

    if not published_keys:
        assert signature.status_code == 404, signature.text[:300]
        assert "Link" not in export.headers
        return

    assert signature.status_code == 200, signature.text[:300]
    assert export.headers.get("Link", "").endswith('rel="signature"')
    envelope = signature.json()
    document = export.json()
    assert envelope["document_uuid"] == document[root]["uuid"]
    assert verify(envelope, document, published_keys), f"{path}: signature does not verify"

    tampered = json.loads(json.dumps(document))
    tampered[root]["metadata"]["title"] = tampered[root]["metadata"]["title"] + " (edited)"
    assert not verify(envelope, tampered, published_keys), f"{path}: a tampered document verified"


def test_signature_endpoint_requires_a_token(anon_client: httpx.Client) -> None:
    response = anon_client.get("/api/v1/ssp_documents/anything/export/signature")
    assert response.status_code == 401
