# frozen_string_literal: true

require "rails_helper"

# #1390 — FedrampSecurityDecisionRecordService writes the SDR from the
# boundary's statements and SSP, and lists what FedRAMP still requires.
RSpec.describe FedrampSecurityDecisionRecordService do
  let(:boundary) do
    create(:authorization_boundary, fedramp_enabled: true, fedramp_package_overview_uri: "https://trust.example/cpo.json",
                                    fedramp_package: { certification_type: "Rev5", certification_path: "Agency",
                                                       certification_class: "B" })
  end
  let(:ssp) { SspDocument.create!(name: "SDR SSP", authorization_boundary: boundary) }
  let(:service) { described_class.new(boundary.reload) }

  def statement(control, status:, prose: nil, params: [])
    control.ssp_control_statements.create!(uuid: SecureRandom.uuid, statement_id: "#{control.control_id}_smt.#{SecureRandom.hex(2)}",
                                           implementation_status: status, implementation_prose: prose,
                                           set_parameters_data: params)
  end

  def record(kind, rule_id, **attributes)
    FedrampStatementService.new(boundary).record(kind: kind, rule_id: rule_id, user: nil, attributes: attributes)
  end

  def schema_errors(doc) = DocumentValidationService.call(JSON.generate(doc), format: "fedramp").errors

  it "writes a valid record with nothing answered yet, naming the overview" do
    doc = described_class.call(boundary)
    expect(doc["certificationPackageOverviewUri"]).to eq("https://trust.example/cpo.json")
    expect(doc["fedRampRequirements"]).to eq([])
    expect(doc["metadata"]).to include("version" => "0", "updateSource" => a_string_including("SPARC #{SparcConfig::VERSION}"))
    expect(schema_errors(doc)).to eq([])
  end

  it "carries the answered rules and KSIs, one statement per paragraph" do
    record("frr", "SDR-CSO-FRR", status: "Implemented", implementation: "SPARC writes it.\n\nNightly.", validation: "Checked.")
    record("ksi", "KSI-CED-RAT", status: "Partially Implemented", tests: [ "quarterly" ],
                                 evidence: [ { evidence_type: "Report", description: "LMS", location: "https://e.example/lms" } ])
    doc = service.call
    expect(doc["fedRampRequirements"].sole).to eq("frrID" => "SDR-CSO-FRR", "frrImplementationStatus" => "Implemented",
                                                  "frrImplementation" => [ "SPARC writes it.", "Nightly." ],
                                                  "frrValidation" => [ "Checked." ])
    ksi = doc["keySecurityIndicators"].sole
    expect(ksi).to include("ksiId" => "KSI-CED-RAT", "ksiTests" => [ "quarterly" ], "ksiImplementation" => [])
    expect(ksi["ksiEvidence"]).to eq([ { "evidenceType" => "Report", "evidenceDescription" => "LMS",
                                         "evidenceLocation" => "https://e.example/lms" } ])
    expect(doc["metadata"]["version"]).to eq("2")
    expect(schema_errors(doc)).to eq([])
    # sparc-k26.1 — the answers are stamped; the record names no release.
    expect(boundary.fedramp_statements.pluck(:rules_version)).to eq([ FedrampRules.version ] * 2)
    expect(doc).to be_a_fedramp_document_naming_no_release
  end

  it "leaves out an answer to a rule that no longer applies to the profile" do
    record("frr", "FRC-APS-ATO", status: "Implemented")
    boundary.update!(fedramp_package: { certification_path: "Program" })
    expect(described_class.new(boundary.reload).call["fedRampRequirements"]).to eq([])
  end

  # sparc-2ud — an answer kept for a rule a newer release removed stays out.
  it "leaves out an answer to a rule FedRAMP's rules no longer have, keeping the ones that apply" do
    applies = boundary.fedramp_applicable_rules.first.id
    record("frr", applies, status: "Implemented")
    boundary.fedramp_statements.create!(kind: "frr", rule_id: "CDS-UTC-AAD", status: "Implemented", implementation: "Done.")
    expect(described_class.new(boundary.reload).call["fedRampRequirements"].map { |r| r["frrID"] }).to eq([ applies ])
  end

  it "writes the SSP's controls with their status, prose and parameters, filling FedRAMP's values for Rev5" do
    ac2 = ssp.ssp_controls.create!(control_id: "ac-2", title: "Account Management")
    statement(ac2, status: "implemented", prose: "SSO only.", params: [ { "param-id" => "ac-02_odp.10", "values" => [ "90 days" ] } ])
    ac61 = ssp.ssp_controls.create!(control_id: "ac-6.1", title: "Authorize Access")
    statement(ac61, status: "implemented")
    statement(ac61, status: "planned")
    na = ssp.ssp_controls.create!(control_id: "ac-8", title: "Banner")
    statement(na, status: "not-applicable")

    controls = service.call["securityControls"].index_by { |c| c["controlId"] }
    expect(controls["AC-2"]).to eq("controlId" => "AC-2", "controlImplementationStatus" => "Implemented",
                                   "controlImplementationDescription" => "SSO only.",
                                   "parameterValues" => [ { "parameterId" => "ac-02_odp.10", "parameterValue" => "90 days" } ])
    expect(controls["AC-6(1)"]["controlImplementationStatus"]).to eq("Partially Implemented")
    expect(controls["AC-6(1)"]["parameterValues"].map { |p| p["parameterId"] }).to include("ac-06.01_odp.02")
    expect(controls["AC-8"]["controlImplementationStatus"]).to eq("Not Applicable")
  end

  # SDR 1.1.2 (FedRAMP/schemas 5ab5b8a) takes FedRAMP's five statuses (Rev5 SDR
  # rule: Implemented, Partially Implemented, Planned, Alternative
  # Implementation, Not Applicable). Each SPARC status maps to the one of the
  # same name; every export must validate.
  describe "control implementation status (SDR 1.1.2)" do
    def status_for(*statuses)
      control = ssp.ssp_controls.create!(control_id: "ac-#{ssp.ssp_controls.count + 2}", title: "Control")
      statuses.each { |status| statement(control, status: status) }
      doc = described_class.new(boundary.reload).call
      expect(schema_errors(doc)).to eq([])
      doc["securityControls"].find { |c| c["controlId"] == control.control_id.upcase }["controlImplementationStatus"]
    end

    {
      "implemented" => "Implemented",
      "partial" => "Partially Implemented",
      "planned" => "Planned",
      "alternative" => "Alternative Implementation",
      "not-applicable" => "Not Applicable"
    }.each do |sparc, fedramp|
      it "exports a #{sparc} control as #{fedramp} and validates against SDR 1.1.2" do
        expect(status_for(sparc)).to eq(fedramp)
      end
    end

    it "covers every SPARC implementation status" do
      expect(described_class::STATUS.keys).to match_array(SspControlStatement::IMPLEMENTATION_STATUSES)
    end

    it "ignores not-applicable parts when the rest agree" do
      expect(status_for("implemented", "not-applicable")).to eq("Implemented")
      expect(status_for("planned", "not-applicable")).to eq("Planned")
    end

    it "reports Not Applicable only when every part is not applicable" do
      expect(status_for("not-applicable", "not-applicable")).to eq("Not Applicable")
    end

    it "reports any other mix as Partially Implemented" do
      expect(status_for("implemented", "planned")).to eq("Partially Implemented")
      expect(status_for("implemented", "alternative")).to eq("Partially Implemented")
      expect(status_for("alternative", "planned", "not-applicable")).to eq("Partially Implemented")
    end

    it "leaves the status out when no part has one" do
      control = ssp.ssp_controls.create!(control_id: "ac-20", title: "Control")
      statement(control, status: nil, prose: "Described only.")
      entry = described_class.new(boundary.reload).call["securityControls"].find { |c| c["controlId"] == "AC-20" }
      expect(entry).not_to have_key("controlImplementationStatus")
    end
  end

  it "writes each component protocol and port range, with encryption and purpose when recorded" do
    ssp.ssp_components.create!(title: "Web", description: "Web tier", component_type: "software", uuid: SecureRandom.uuid,
                               props_data: [ { "name" => "encryption", "value" => "TLS 1.3" } ],
                               protocols_data: [ { "uuid" => SecureRandom.uuid, "name" => "https", "title" => "HTTPS",
                                                   "port-ranges" => [ { "start" => 443, "end" => 443, "transport" => "TCP" },
                                                                      { "start" => 8000, "end" => 8010, "transport" => "TCP" } ] } ])
    expect(service.call["portsAndProtocols"]).to eq([
      { "serviceName" => "Web: HTTPS", "portNumber" => "443", "transportProtocol" => "TCP", "encryption" => "TLS 1.3", "purpose" => "Web tier" },
      { "serviceName" => "Web: HTTPS", "portNumber" => "8000-8010", "transportProtocol" => "TCP", "encryption" => "TLS 1.3", "purpose" => "Web tier" }
    ])
  end

  it "raises MissingPackageOverview without an overview address" do
    boundary.update!(fedramp_package_overview_uri: nil)
    expect { service.call }.to raise_error(FedrampVulnerabilityReportService::MissingPackageOverview)
  end

  it "raises InvalidReport, never returning the record, when its own output fails validation" do
    invalid = DocumentValidationService::Result.new(format: "fedramp", document_type: "x", schema: {}, warnings: [],
                                                    warnings_total: 0, errors: [ { check: "schema", pointer: "/metadata", message: "bad" } ])
    allow(DocumentValidationService).to receive(:call).and_return(invalid)
    expect { service.call }.to raise_error(FedrampVulnerabilityReportService::InvalidReport)
  end

  describe "#gaps" do
    it "lists unanswered rules, the Rev5 baseline controls missing from the SSP, and ports and protocols" do
      ssp
      gaps = service.gaps
      expect(gaps).to include(a_string_matching(/\A\d+ FedRAMP rules not answered: /),
                              a_string_matching(/\A\d+ Rev5 Class B baseline controls not in the SSP: ac-1/),
                              "No ports and protocols recorded on the SSP's components")
      expect(gaps.join).not_to include("Key Security Indicator")
    end

    it "asks for an SSP and the KSIs for 20x" do
      boundary.update!(fedramp_package: { certification_type: "20x", certification_path: "Program" })
      gaps = described_class.new(boundary.reload).gaps
      expect(gaps).to include("Link an SSP to the boundary",
                              a_string_matching(/\A40 Key Security Indicators not answered \(required for 20x Class B\)/))
      expect(gaps.join).not_to include("baseline")
    end

    # sparc-8rw — the force depends on the class: until it is known, every KSI
    # counts as required.
    # The forces FedRAMP's schema allows beyond MUST and MAY, on KSIs written
    # for the case: SHOULD reads as recommended, any other force by itself, and
    # a KSI with no force for the class counts as required.
    it "names SHOULD KSIs as recommended, other forces by the force, and counts a KSI with no force as required" do
      ksi = ->(id, forces) { FedrampRules::Ksi.new(id: id, name: id, statement: "S.", controls: [], force_by_class: forces) }
      allow(FedrampRules).to receive(:ksis).and_return(
        [ ksi.("KSI-TST-SHD", "B" => "SHOULD"), ksi.("KSI-TST-MNT", "B" => "MUST NOT"), ksi.("KSI-TST-NON", {}) ]
      )
      gaps = ksi_gaps("B")
      expect(gaps).to contain_exactly(
        "1 Key Security Indicator not answered (required for 20x Class B): KSI-TST-NON",
        "1 recommended Key Security Indicator not answered (SHOULD for 20x Class B): KSI-TST-SHD",
        "1 Key Security Indicator not answered (MUST NOT for 20x Class B): KSI-TST-MNT"
      )
    end

    it "counts every KSI as required for 20x while the class is unknown" do
      boundary.update!(fedramp_package: { certification_type: "20x", certification_path: "Program", certification_class: "" })
      gaps = described_class.new(boundary.reload).gaps.grep(/Key Security Indicator/)
      expect(gaps).to contain_exactly(a_string_matching(/\A46 Key Security Indicators not answered \(required for 20x\): /))
    end

    # sparc-8rw — with the class known, only the KSIs FedRAMP makes MUST for
    # it are required; the optional (MAY) ones unanswered are named apart.
    def ksi_gaps(klass, answered: [])
      boundary.update!(fedramp_package: { certification_type: "20x", certification_path: "Program", certification_class: klass })
      answered.each { |id| boundary.fedramp_statements.create!(kind: "ksi", rule_id: id, status: "Implemented") }
      described_class.new(boundary.reload).gaps.grep(/Key Security Indicator/)
    end

    it "requires for 20x Class B only the 40 KSIs FedRAMP makes MUST, and names the optional ones unanswered apart" do
      gaps = ksi_gaps("B", answered: %w[KSI-CED-RAT KSI-SVC-VCM])
      expect(gaps.size).to eq(2)
      expect(gaps[0]).to match(/\A39 Key Security Indicators not answered \(required for 20x Class B\): /)
      expect(gaps[0]).not_to include("KSI-CNA-EIS")
      expect(gaps[1]).to start_with("5 optional Key Security Indicators not answered (MAY for 20x Class B): " \
                                    "KSI-CNA-EIS, KSI-MLA-ALA, KSI-MLA-EVC, KSI-SVC-PRR, KSI-SVC-RUD")
    end

    it "requires for 20x Class A only its 3 MUST KSIs, and names its 43 optional ones apart" do
      gaps = ksi_gaps("A")
      expect(gaps[0]).to eq("3 Key Security Indicators not answered (required for 20x Class A): KSI-CMT-LMC, KSI-CNA-RNT, KSI-SVC-SIN")
      expect(gaps[1]).to match(/\A43 optional Key Security Indicators not answered \(MAY for 20x Class A\): /)
    end

    it "names nothing optional for 20x Class C, where every KSI is MUST, and nothing once all are answered" do
      expect(ksi_gaps("C")).to contain_exactly(a_string_matching(/\A46 Key Security Indicators not answered \(required for 20x Class C\)/))
      expect(ksi_gaps("C", answered: FedrampRules.ksis.map(&:id))).to eq([])
    end

    it "asks for the profile first" do
      boundary.update!(fedramp_package: { certification_class: "" })
      expect(described_class.new(boundary.reload).gaps).to include("Set the FedRAMP certification type, path and class")
    end
  end

  # sparc-k26.1 — the answers the record carries that were given under another
  # FedRAMP rules release, or with none recorded: the receiver checks them.
  # Owner decision (3) "A": a list apart from #gaps, which X-SPARC-SDR-Gaps
  # counts as what FedRAMP still requires; nothing in it blocks the download.
  describe "#to_review" do
    let(:rules) { boundary.fedramp_applicable_rules.first(3).map(&:id) }

    def released(rule_id, release)
      boundary.fedramp_statements.where(rule_id: rule_id).update_all(rules_version: release)
    end

    it "is empty while every answer the record carries was given under the release in force" do
      record("frr", rules[0], status: "Implemented")
      record("ksi", "KSI-CED-RAT", status: "Implemented")
      expect(service.to_review).to eq([])
    end

    it "names the answers given under each other release, then those with none, and leaves #gaps alone" do
      rules.each { |id| record("frr", id, status: "Implemented") }
      record("ksi", "KSI-CED-RAT", status: "Implemented")
      record("ksi", "KSI-SVC-VCM", status: "Implemented")
      released(rules[0], "CR26.v32")
      released("KSI-CED-RAT", "CR26.v32")
      released(rules[1], "CR26.v31")
      released("KSI-SVC-VCM", nil)
      gaps_before = described_class.new(boundary.reload).gaps
      review = described_class.new(boundary.reload).to_review
      expect(review).to eq([
        "1 answer given under another release (CR26.v31): #{rules[1]}",
        "2 answers given under another release (CR26.v32): #{rules[0]}, KSI-CED-RAT",
        "1 answer with no release recorded: KSI-SVC-VCM"
      ])
      expect(described_class.new(boundary.reload).gaps).to eq(gaps_before)
      expect(gaps_before.join).not_to include("release")
    end

    it "names every answer once the rules move on, under the release it was given" do
      record("frr", rules[0], status: "Implemented")
      allow(FedrampRules).to receive(:version).and_return("CR26.v34")
      expect(described_class.new(boundary.reload).to_review)
        .to eq([ "1 answer given under another release (CR26.v33): #{rules[0]}" ])
    end

    it "leaves out what the record does not carry: a rule that no longer applies, and an empty answer" do
      record("frr", "FRC-APS-ATO", status: "Implemented")
      boundary.fedramp_statements.create!(kind: "frr", rule_id: rules[0])
      boundary.fedramp_statements.update_all(rules_version: "CR26.v32")
      boundary.update!(fedramp_package: { certification_path: "Program" })
      expect(described_class.new(boundary.reload).to_review).to eq([])
    end

    it "samples the first #{described_class::GAP_SAMPLE} and counts the rest" do
      ids = FedrampRules.ksis.first(12).map(&:id)
      ids.each { |id| record("ksi", id, status: "Implemented") }
      boundary.fedramp_statements.update_all(rules_version: nil)
      expect(described_class.new(boundary.reload).to_review)
        .to eq([ "12 answers with no release recorded: #{ids.first(10).join(', ')}, and 2 more" ])
    end

    it "still writes a record that validates" do
      record("frr", rules[0], status: "Implemented")
      released(rules[0], nil)
      fresh = described_class.new(boundary.reload)
      expect(fresh.to_review.size).to eq(1)
      expect(schema_errors(fresh.call)).to eq([])
    end
  end
end
