# frozen_string_literal: true

require "rails_helper"

# The warning shown on a document page when import replaced its UUID. It must
# explain the reason import actually stored. It tested for
# "non_rfc4122_placeholder", which import never stores, so the format and
# placeholder cases always fell through to the generic text. The stored
# reasons are "collision", "non_rfc4122_format" and "placeholder_pattern"
# (OscalMetadata#assign_oscal_uuid!); records written before this change keep
# their codes, so the codes are not renamed.
RSpec.describe "shared/_uuid_replaced_warning.html.erb", type: :view do
  def render_for(meta)
    document = build_stubbed(:cdef_document, import_metadata: { "uuid_replaced" => true, "original_uuid" => "orig" }.merge(meta))
    render partial: "shared/uuid_replaced_warning", locals: { document: document }
    rendered
  end

  it "explains a UUID version OSCAL does not allow, naming v4 and v5" do
    html = render_for("uuid_replace_reason" => "non_rfc4122_format")
    expect(html).to include("OSCAL requires a version 4 or version 5 UUID")
    expect(html).not_to include("v4 UUID")
  end

  it "explains a placeholder UUID" do
    expect(render_for("uuid_replace_reason" => "placeholder_pattern")).to include("placeholder")
  end

  it "still explains the legacy placeholder code" do
    expect(render_for("uuid_replace_reason" => "non_rfc4122_placeholder")).to include("placeholder")
  end

  it "explains a collision" do
    expect(render_for("uuid_replace_reason" => "collision", "uuid_collision_with" => 7)).to include("matched an existing document")
  end

  it "renders nothing when the UUID was kept" do
    document = build_stubbed(:cdef_document, import_metadata: {})
    render partial: "shared/uuid_replaced_warning", locals: { document: document }
    expect(rendered.strip).to be_empty
  end
end
