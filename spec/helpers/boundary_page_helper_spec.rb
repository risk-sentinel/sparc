# frozen_string_literal: true

require "rails_helper"

# #1251 — a Boundary Completeness row links only to a place its work is done.
RSpec.describe BoundaryPageHelper, type: :helper do
  describe "#completeness_action" do
    let(:boundary) { create(:authorization_boundary) }

    it "offers no link for a section that has no place to act on it" do
      expect(helper.completeness_action({ key: "not_a_section" }, boundary)).to be_nil
    end
  end
end
