# frozen_string_literal: true

require "rails_helper"

# #1423 -- RFC 8785 (JCS). The vectors are the RFC's own (section 3.2.2 and
# 3.2.3, Appendix B), kept verbatim in non-interpolating heredocs, so this
# canonicalizer produces the bytes any other JCS implementation does.
RSpec.describe JsonCanonicalizer do
  def jcs(json) = described_class.canonicalize(JSON.parse(json))

  it "matches RFC 8785 section 3.2.2 (whitespace, numbers, strings, literals)" do
    input = <<~'JSON'.chomp
      {"numbers": [333333333.33333329, 1E30, 4.50, 2e-3, 0.000000000000000000000000001], "string": "\u20ac$\u000F\u000aA'\u0042\u0022\u005c\\\"\/", "literals": [null, true, false]}
    JSON
    expected = <<~'JSON'.chomp
      {"literals":[null,true,false],"numbers":[333333333.3333333,1e+30,4.5,0.002,1e-27],"string":"€$\u000f\nA'B\"\\\\\"/"}
    JSON
    expect(jcs(input)).to eq(expected)
  end

  it "sorts keys by UTF-16 code units (RFC 8785 section 3.2.3)" do
    input = <<~'JSON'.chomp
      {"\u20ac": "Euro Sign", "\r": "Carriage Return", "\ufb33": "Hebrew Letter Dalet With Dagesh", "1": "One", "\ud83d\ude00": "Emoji: Grinning Face", "\u0080": "Control", "\u00f6": "Latin Small Letter O With Diaeresis"}
    JSON
    codepoints = JSON.parse(jcs(input)).keys.map { |k| k.codepoints.first }
    expect(codepoints).to eq([ 0x0D, 0x31, 0x80, 0xF6, 0x20AC, 0x1F600, 0xFB33 ])
  end

  {
    "0" => "0", "-0.0" => "0", "1e21" => "1e+21", "1e20" => "100000000000000000000",
    "0.000001" => "0.000001", "1e-7" => "1e-7", "-1.5" => "-1.5", "5e-324" => "5e-324",
    "1.7976931348623157e308" => "1.7976931348623157e+308", "9007199254740992" => "9007199254740992",
    "295147905179352825856" => "295147905179352830000", "123456789" => "123456789"
  }.each do |source, canonical|
    it "writes the number #{source} as #{canonical} (ECMAScript form)" do
      expect(jcs("[#{source}]")).to eq("[#{canonical}]")
    end
  end

  it "gives the same bytes whatever the input's whitespace and key order" do
    a = '{"b": [1, {"y": 2, "x": 1}], "a": "z"}'
    b = "{\n  \"a\": \"z\",\n  \"b\": [ 1, { \"x\": 1, \"y\": 2 } ]\n}"
    expect(jcs(a)).to eq(jcs(b))
    expect(jcs(a)).to eq('{"a":"z","b":[1,{"x":1,"y":2}]}')
  end

  it "refuses values JSON cannot carry" do
    expect { described_class.canonicalize([ Float::NAN ]) }.to raise_error(JsonCanonicalizer::Error)
    expect { described_class.canonicalize({ a: 1 }) }.to raise_error(JsonCanonicalizer::Error)
  end
end
