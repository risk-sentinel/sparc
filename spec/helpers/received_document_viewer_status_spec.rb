# frozen_string_literal: true

require "rails_helper"

# The received-document viewer's status badge tone. SDR 1.1.2's control
# statuses (FedRAMP/schemas 5ab5b8a) each get the tone of what they mean:
# in place, not yet in place, or out of scope.
RSpec.describe ReceivedDocumentViewerHelper, type: :helper do
  def tone(value) = helper.viewer_status(value)[/sparc-status--(\w+)/, 1]

  {
    "Implemented" => "success",
    "Alternative Implementation" => "success",
    "Partially Implemented" => "warning",
    "Planned" => "warning",
    "Not Applicable" => "warning",
    "Not Implemented" => "danger"
  }.each do |status, expected|
    it "shows #{status} as #{expected}" do
      expect(tone(status)).to eq(expected)
    end
  end
end
