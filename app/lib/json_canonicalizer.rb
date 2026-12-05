# frozen_string_literal: true

# #1423 — RFC 8785 JSON Canonicalization Scheme (JCS).
#
# A signature over a JSON document has to survive the document being parsed
# and written out again (pretty-printed, keys reordered, stored in a cache).
# JCS gives every JSON value exactly one byte form, so the signer and every
# verifier hash the same bytes whatever whitespace or key order they received.
# It is the form SPARC Horizon signs and verifies its own documents with.
#
# The rules (RFC 8785 section 3.2):
#   * no whitespace;
#   * object members sorted by their names' UTF-16 code units;
#   * strings escaped minimally: only `"` `\` and U+0000..U+001F, the five with
#     short forms as `\b \t \n \f \r`, the rest as lowercase `\u00xx`;
#     everything else, including non-ASCII, as raw UTF-8;
#   * numbers in ECMAScript's Number.prototype.toString form.
#
# NIST 800-53: SI-7 (integrity of the signed bytes), SC-13 (the signature).
module JsonCanonicalizer
  class Error < StandardError; end

  SHORT_ESCAPES = { "\b" => "\\b", "\t" => "\\t", "\n" => "\\n", "\f" => "\\f", "\r" => "\\r",
                    "\"" => "\\\"", "\\" => "\\\\" }.freeze

  extend self

  # value: a parsed JSON value (Hash, Array, String, Integer, Float, true,
  # false, nil). Returns the canonical UTF-8 string.
  def canonicalize(value)
    out = +""
    write(value, out)
    out
  end

  def write(value, out)
    case value
    when Hash
      out << "{"
      value.keys.each { |k| raise Error, "object keys must be strings" unless k.is_a?(String) }
      value.keys.sort_by { |k| k.encode("UTF-16BE").unpack("n*") }.each_with_index do |key, i|
        out << "," if i.positive?
        write_string(key, out)
        out << ":"
        write(value[key], out)
      end
      out << "}"
    when Array
      out << "["
      value.each_with_index do |item, i|
        out << "," if i.positive?
        write(item, out)
      end
      out << "]"
    when String  then write_string(value, out)
    when Integer then out << number(value.to_f, integer: value)
    when Float   then out << number(value)
    when true    then out << "true"
    when false   then out << "false"
    when nil     then out << "null"
    else raise Error, "not a JSON value: #{value.class}"
    end
  end

  def write_string(str, out)
    out << "\""
    str.to_s.encode("UTF-8").each_char do |ch|
      out << if SHORT_ESCAPES.key?(ch)
               SHORT_ESCAPES[ch]
      elsif ch.ord < 0x20
               format("\\u%04x", ch.ord)
      else
               ch
      end
    end
    out << "\""
  end

  # ECMAScript Number.prototype.toString (ECMA-262 7.1.12.1). An Integer within
  # the exactly-representable range is written as is; anything else goes
  # through the double it parses to, as a JavaScript verifier would see it.
  def number(float, integer: nil)
    raise Error, "NaN and Infinity are not JSON" if float.nan? || float.infinite?
    return "0" if float.zero?
    return integer.to_s if integer && integer.abs <= 2**53

    negative = float.negative?
    digits, exponent = shortest_digits(float.abs)
    k = digits.length
    n = exponent # the decimal point sits after `n` digits

    text = decimal_text(digits, k, n)
    negative ? "-#{text}" : text
  end

  # Number::toString steps 6-10: where the decimal point and exponent go, for
  # `k` significant `digits` with the point after `n` of them.
  def decimal_text(digits, k, n)
    if k <= n && n <= 21
      digits + ("0" * (n - k))
    elsif n.positive? && n <= 21
      "#{digits[0, n]}.#{digits[n..]}"
    elsif n > -6 && n <= 0
      "0.#{'0' * -n}#{digits}"
    else
      e = n - 1
      mantissa = k == 1 ? digits : "#{digits[0]}.#{digits[1..]}"
      "#{mantissa}e#{e.negative? ? '-' : '+'}#{e.abs}"
    end
  end

  # The shortest decimal digits that round-trip to `float` (Ruby's Float#to_s
  # already finds them) and the position of the decimal point.
  def shortest_digits(float)
    repr = float.to_s # e.g. "123.45", "1.0e-07", "1.2345e+21"
    mantissa, exp = repr.split("e")
    int_part, frac_part = mantissa.split(".")
    frac_part = "" if frac_part == "0"
    all = int_part + frac_part.to_s
    point = int_part.length + exp.to_i
    stripped = all.sub(/\A0+/, "")
    point -= all.length - stripped.length
    stripped = stripped.sub(/0+\z/, "")
    [ stripped.empty? ? "0" : stripped, point ]
  end
end
