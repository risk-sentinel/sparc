# frozen_string_literal: true

require "rails_helper"

# GHSA-fmhr-2h97-2qjq: before rubyzip 3.9.0, `entry.get_input_stream.read`
# inflated the whole entry whatever its declared size, so a small zip could
# force gigabytes into memory. extract_xml reads U_CCI_List.xml that way, from
# a zip downloaded from the operator-configured SparcConfig.disa_cci_url.
RSpec.describe CciRefreshService do
  let(:converter) do
    Converter.create!(
      name: "CCI", converter_type: "cci_to_nist", source_framework: "DISA",
      target_framework: "NIST SP 800-53", version: "v0", description: "d", status: "complete"
    )
  end

  # A real zip holding one U_CCI_List.xml entry. Zip64 extra fields are
  # suppressed so the 32-bit size fields hold the real sizes rather than the
  # 0xFFFFFFFF sentinel. With declared_size, the uncompressed-size fields in the
  # local header (offset 22) and the central directory header (offset 24) are
  # rewritten to that value, so the entry inflates to far more than it declares;
  # every other field stays honest.
  def cci_zip(content, declared_size: nil)
    bytes = Zip::OutputStream.write_buffer(StringIO.new, suppress_extra_fields: :zip64) do |zip|
      zip.put_next_entry("U_CCI_List.xml")
      zip.write(content)
    end.string.b
    return bytes unless declared_size

    packed = [ declared_size ].pack("V")
    raise "no local header" unless bytes.start_with?("PK\x03\x04".b)
    bytes[22, 4] = packed
    central = bytes.index("PK\x01\x02".b) or raise "no central directory header"
    bytes[central + 24, 4] = packed
    bytes
  end

  def stub_download(bytes)
    remote = double("disa_cci_url")
    allow(remote).to receive(:open) { |*_args, &block| block.call(StringIO.new(bytes)) }
    allow(URI).to receive(:parse).and_call_original
    allow(URI).to receive(:parse).with(SparcConfig.disa_cci_url).and_return(remote)
  end

  describe ".call" do
    it "rejects a CCI zip whose entry inflates past its declared size, as an Invalid ZIP archive error caused by Zip::EntrySizeError" do
      converter.converter_entries.create!(source_id: "CCI-000001", target_id: "AC-1")
      stub_download(cci_zip("<cci_list>#{'A' * 2.megabytes}</cci_list>", declared_size: 10))

      expect { described_class.call(converter) }.to raise_error(CciRefreshService::Error) { |error|
        expect(error.message).to start_with("Invalid ZIP archive:")
        expect(error.cause).to be_a(Zip::EntrySizeError)
      }
      expect(converter.converter_entries.pluck(:source_id)).to eq([ "CCI-000001" ])
    end

    it "still extracts the XML from a zip whose sizes are honest" do
      stub_download(cci_zip("<not_a_cci_list/>"))

      # Getting as far as the XML check proves extract_xml read the entry.
      expect { described_class.call(converter) }
        .to raise_error(CciRefreshService::Error, "XML missing <cci_list> root element")
    end
  end
end
