# frozen_string_literal: true

require "rails_helper"

# #1390 — which FedRAMP rules apply to a provider's certification profile.
RSpec.describe FedrampRules do
  def ids(type, path, klass) = described_class.applicable(type: type, path: path, klass: klass).map(&:id)

  it "offers the types, paths and classes FedRAMP's subsets name" do
    expect(described_class.profile_choices).to eq(types: %w[20x Rev5], paths: %w[Program Agency], classes: %w[A B C D])
  end

  it "returns nothing until the profile is complete" do
    expect(described_class.applicable(type: "20x", path: "Program", klass: nil)).to eq([])
  end

  it "returns only rules that affect providers, each once" do
    rules = ids("20x", "Program", "B")
    expect(rules).to eq(rules.uniq)
    expect(rules).to include("SDR-CSO-FRR", "VER-RPT-VDT", "FRC-CSO-PKG")
    # Agencies' and FedRAMP's own rules are never the provider's to answer.
    affects = described_class.data["FRR"].values.flat_map { |f| f["data"].values.flat_map(&:values) }
                              .reduce({}, :merge)
    expect(rules.map { |id| affects.fetch(id)["affects"] }).to all(include("Providers"))
  end

  it "keeps 20x-only rules from Rev5 and Rev5-only rules from 20x" do
    expect(ids("20x", "Program", "B")).to include("FRC-CSX-MAS")
    expect(ids("20x", "Program", "B")).not_to include("FRC-CSF-BSL")
    expect(ids("Rev5", "Agency", "B")).to include("FRC-CSF-BSL", "FRC-APS-ATO")
    expect(ids("Rev5", "Agency", "B")).not_to include("FRC-CSX-MAS")
  end

  it "keeps the Agency subset to the Agency path" do
    expect(ids("Rev5", "Program", "C")).not_to include("FRC-APS-ATO")
  end

  it "names the vendored release as FedRAMP does, baseline and version (CR26.v33)" do
    expect(described_class.version).to eq("CR26.v33")
    expect(described_class.version).not_to eq(described_class.data.dig("info", "version"))
  end

  it "reads every KSI" do
    expect(described_class.ksis.size).to eq(46)
    ksi = described_class.find_ksi("KSI-CED-RAT")
    expect(ksi.theme).to eq("KSI-CED")
    expect(ksi.controls).to include("at-2")
  end

  it "reads the Rev5 baselines for Classes B–D as catalog control ids" do
    expect(described_class.rev5_baseline("B")).to include("ac-1", "at-2.2")
    expect(described_class.rev5_baseline("D").size).to be > described_class.rev5_baseline("C").size
    expect(described_class.rev5_baseline("A")).to eq([])
  end

  it "reads FedRAMP's assigned parameter values by catalog control id" do
    expect(described_class.control_parameters.fetch("ac-6.1")).to include("ac-06.01_odp.02" => "all functions not publicly accessible")
  end

  it "reads a rule's deadline, and an incident report's by class and N-rating with the class's force" do
    expect(described_class.timeframe("SCN-TRF-NIP")).to eq([ "bizdays", 30 ])
    expect(described_class.incident_timeframe("IEC-CSO-IIR", "A", 1)).to eq([ "bizdays", 1, "SHOULD" ])
    expect(described_class.incident_timeframe("IEC-CSO-IIR", "D", 5)).to eq([ "hours", 0.25, "MUST" ])
    expect(described_class.incident_timeframe("IEC-CSO-IIR", "C", 0)).to be_nil
    expect { described_class.timeframe("XXX-YYY-ZZZ") }.to raise_error(KeyError)
    expect(described_class.definition("FRD-TRF")["term"]).to eq("Transformative Change")
  end

  it "maps FedRAMP control ids to catalog ids" do
    expect(described_class.control_id("AC-02 (01)")).to eq("ac-2.1")
    expect(described_class.control_id("SC-07")).to eq("sc-7")
  end

  # sparc-aza — a class entry in varies_by_class overrides the common rule field
  # by field, and its `applicable` flag adds or removes the class (FedRAMP/rules
  # README, "FRR And KSI Overrides" and "FRR Class Applicability").
  describe "class override resolution" do
    def snapshot(type, path, klass)
      described_class.applicable(type: type, path: path, klass: klass)
                     .map { |r| [ r.id, r.force, Digest::SHA256.hexdigest(r.statement.to_s) ] }
    end

    def each_profile_rule(doc)
      doc["FRR"].each_value do |family|
        family["data"].each_value { |groups| groups.each_value { |rules| rules.each { |id, rule| yield id, rule } } }
      end
    end

    # The release SPARC vendored before CR26.v33, kept as a spec fixture
    # (spec/fixtures/fedramp/2026.11.02.01) so the older format stays covered.
    context "on the 2026.11.02.01 rules" do
      let(:baseline) { JSON.parse(file_fixture("../fedramp/vendored_2026.11.02.01_resolution.json").read) }

      before do
        stub_const("FedrampRules::PATH", Rails.root.join("spec/fixtures/fedramp/2026.11.02.01/fedramp-consolidated-rules.json"))
        described_class.reset!
      end

      after { described_class.reset! }

      it "is the file the baseline was recorded from, named by its version alone (no baseline in that format)" do
        expect(described_class.version).to eq(baseline.fetch("rules_version"))
        expect(described_class.version).to eq("2026.11.02.01")
      end

      it "uses the class's own wording and force for a rule that varies by class" do
        b = described_class.find_rule("FRC-APP-FIA", type: "20x", path: "Program", klass: "B")
        expect(b.force).to eq("MUST")
        expect(b.statement).to start_with("Providers seeking Class B Certification MUST")
      end

      it "adds the rules FedRAMP lists for Class A, with the force of the list" do
        a = described_class.applicable(type: "20x", path: "Program", klass: "A").index_by(&:id)
        expect(a.fetch("FRC-CLA-ASF").force).to eq("MUST")                  # the Class A subset itself
        expect(a.fetch("CDS-CSO-UTC").force).to eq("MUST")                  # FRC-CLA-MFR
        expect(a.fetch("IEC-CSO-IIR").force).to eq("SHOULD")                # FRC-CLA-RFR
        expect(a.fetch("CMU-CSO-UVM").force).to eq("MAY")                   # FRC-CLA-OFR
        expect(a.fetch("FRC-APP-FIA").statement).to start_with("Providers seeking Class A Certification MAY")
        expect(a).not_to have_key("VER-RPT-VDT")
      end

      # The resolver before sparc-aza dropped a class's own supporting
      # information (it read only the statement and force from the class
      # entry); FedRAMP's README has the class entry's field replace the common
      # one. Ids, statements and forces are unchanged (the baseline below).
      it "carries the class's own following information, which the class entry supplies" do
        %w[A B C D].each do |klass|
          expected = described_class.raw_rule("IEC-CSO-IIR").dig("varies_by_class", klass.downcase, "following_information")
          expect(expected).to be_present
          expect(described_class.find_rule("IEC-CSO-IIR", type: "20x", path: "Program", klass: klass).following_information)
            .to eq(expected), "IEC-CSO-IIR Class #{klass}"
        end
        c = described_class.raw_rule("SDR-CSX-KMT").dig("varies_by_class", "c", "following_information")
        expect(described_class.find_rule("SDR-CSX-KMT", type: "20x", path: "Program", klass: "C").following_information).to eq(c)
      end

      it "returns exactly the recorded rule set, forces and statements for every type, path and class" do
        baseline.fetch("applicable").each do |key, expected|
          type, path, klass = key.split("|")
          expect(snapshot(type, path, klass)).to eq(expected), "#{key} differs from the recorded baseline"
        end
        expect(baseline.fetch("applicable").size).to eq(16)
      end

      it "returns exactly the recorded incident report deadlines and forces" do
        baseline.fetch("incident_timeframes").each do |key, expected|
          id, klass, pain = key.split("|")
          expect(described_class.incident_timeframe(id, klass, Integer(pain))).to eq(expected), key
        end
      end
    end

    context "on CR26.v33" do
      let(:release) { Rails.root.join("spec/fixtures/fedramp/cr26v33") }
      let(:profiles) do
        { [ "20x", "A" ] => "20x/fedramp-providers-20x-class-a-rules.json",
          [ "20x", "B" ] => "20x/fedramp-providers-20x-class-b-rules.json",
          [ "20x", "C" ] => "20x/fedramp-providers-20x-class-c-rules.json",
          [ "Rev5", "B" ] => "rev5/fedramp-providers-rev5-class-b-rules.json",
          [ "Rev5", "C" ] => "rev5/fedramp-providers-rev5-class-c-rules.json",
          [ "Rev5", "D" ] => "rev5/fedramp-providers-rev5-class-d-rules.json" }
      end

      def profile(file) = JSON.parse(release.join(file).read)

      before { described_class.reset! }

      it "is what SPARC vendors, byte for byte the release's consolidated rules" do
        release_file = JSON.parse(release.join("provenance.json").read).dig("files", "fedramp-consolidated-rules.json")
        expect(Digest::SHA256.hexdigest(File.binread(described_class::PATH))).to eq(release_file.fetch("sha256"))
      end

      it "returns, for each of FedRAMP's six provider profiles, its rules with its statement, force and supporting information" do
        profiles.each do |(type, klass), file|
          expected = {}
          each_profile_rule(profile(file)) do |id, rule|
            expected[id] = [ rule["statement"], rule["force"], Array(rule["following_information"]) ]
          end
          actual = %w[Program Agency].flat_map { |path| described_class.applicable(type: type, path: path, klass: klass) }
                                     .to_h { |r| [ r.id, [ r.statement, r.force, r.following_information ] ] }
          expect(actual.keys).to match_array(expected.keys), "#{type} Class #{klass}: rule ids differ"
          expected.each { |id, want| expect(actual[id]).to eq(want), "#{type} Class #{klass} #{id}" }
        end
      end

      it "keeps the Security Decision Record and public information rules for every class FedRAMP profiles" do
        profiles.each_key do |type, klass|
          expect(ids(type, "Program", klass)).to include("SDR-CSO-FRR", "CDS-CSO-PUB"), "#{type} Class #{klass}"
        end
      end

      it "gives the Class A final incident report the common force it inherits" do
        rule = described_class.find_rule("IEC-CSO-FIR", type: "20x", path: "Program", klass: "A")
        expect(rule.force).to eq("MUST")
        expect(described_class.incident_timeframe("IEC-CSO-FIR", "A", 3)).to eq([ "bizdays", 3, "MUST" ])
      end

      it "resolves each incident report deadline and force as FedRAMP's profiles do" do
        checked = 0
        profiles.each do |(_type, klass), file|
          each_profile_rule(profile(file)) do |id, rule|
            next unless %w[IEC-CSO-IIR IEC-CSO-OIR IEC-CSO-FIR].include?(id)

            (0..5).each do |pain|
              frame = rule.dig("pain_timeframes", pain.to_s)&.values&.first
              want = frame && [ frame.fetch("timeframe_type"), frame.fetch("timeframe_num"), rule["force"] ]
              expect(described_class.incident_timeframe(id, klass, pain)).to eq(want), "#{id} Class #{klass} N#{pain}"
              checked += 1
            end
          end
        end
        expect(checked).to be > 0
      end

      # sparc-8rw — a KSI's force reads for a class by the same override rule
      # as an FRR rule's. FedRAMP's 20x profiles (A, B, C) state the force
      # each indicator resolves to; Rev5 profiles carry no KSIs.
      it "gives each KSI, for each 20x class, the force FedRAMP's 20x profiles give it" do
        profiles.each do |(type, klass), file|
          next unless type == "20x"

          expected = profile(file)["KSI"].values.flat_map { |t| t["indicators"].map { |id, ind| [ id, ind["force"] ] } }.to_h
          actual = described_class.ksis.to_h { |k| [ k.id, k.force(klass) ] }
          expect(actual).to eq(expected), "20x Class #{klass}"
        end
        expect(described_class.ksis.map { |k| k.force("B") }.tally).to eq("MUST" => 40, "MAY" => 6)
        expect(described_class.ksis.select { |k| k.force("B") == "MAY" }.map(&:id))
          .to match_array(%w[KSI-CNA-EIS KSI-MLA-ALA KSI-MLA-EVC KSI-SVC-PRR KSI-SVC-RUD KSI-SVC-VCM])
        expect(described_class.ksis.select { |k| k.force("A") == "MUST" }.map(&:id))
          .to match_array(%w[KSI-CMT-LMC KSI-CNA-RNT KSI-SVC-SIN])
      end

      it "gives every KSI FedRAMP's Class D force, MUST, and no force for a class it does not have" do
        expect(described_class.ksis.map { |k| k.force("D") }.uniq).to eq([ "MUST" ])
        expect(described_class.find_ksi("KSI-CED-RAT").force_by_class).to eq("A" => "MAY", "B" => "MUST", "C" => "MUST", "D" => "MUST")
        expect(described_class.find_ksi("KSI-CED-RAT").force(nil)).to be_nil
        expect(described_class.find_ksi("KSI-CED-RAT").force("G")).to be_nil
      end

      it "has no Class A lists and builds Class A from the rules themselves" do
        expect(described_class.data.dig("FRR", "FRC", "data", "all", "CLA")).not_to include("FRC-CLA-MFR")
        expect { described_class.applicable(type: "20x", path: "Program", klass: "A") }.not_to raise_error
      end
    end

    context "with rules written to exercise each override case" do
      let(:rules) do
        {
          "TST-CSO-INH" => { "name" => "Inherits", "statement" => "Common.", "force" => "MUST", "affects" => [ "Providers" ],
                             "following_information" => [ "one", "two" ],
                             "varies_by_class" => { "c" => { "force" => "SHOULD", "following_information" => [] } } },
          "TST-CSO-OFF" => { "name" => "Off for C", "statement" => "Common.", "force" => "MUST", "affects" => [ "Providers" ],
                             "varies_by_class" => { "c" => { "applicable" => false } } },
          "TST-CSO-ADD" => { "name" => "Adds D", "statement" => "Common.", "force" => "MAY", "affects" => [ "Providers" ],
                             "varies_by_class" => { "d" => { "applicable" => true, "statement" => "Class D." } } },
          "TST-CSO-NON" => { "name" => "No wording", "affects" => [ "Providers" ],
                             "varies_by_class" => { "b" => { "statement" => "Class B only.", "force" => "MUST" } } }
        }
      end
      let(:data) do
        { "info" => { "version" => "test" }, "KSI" => {}, "CTL" => {},
          "FRR" => { "TST" => { "info" => { "name" => "Test",
                                            "subsets" => { "CSO" => { "applicability" => { "types" => [ "20x", "Rev5" ], "paths" => [ "Program" ],
                                                                                         "classes" => [ "B", "C" ] } } } },
                                "data" => { "all" => { "CSO" => rules } } } } }
      end

      before do
        allow(described_class).to receive(:data).and_return(data)
        described_class.reset!
      end

      after { described_class.reset! }

      def rule(id, klass, path: "Program") = described_class.find_rule(id, type: "20x", path: path, klass: klass)

      it "inherits every common field when the class has no entry" do
        expect(rule("TST-CSO-INH", "B")).to have_attributes(statement: "Common.", force: "MUST", following_information: %w[one two])
      end

      it "replaces only the fields the class entry gives, an empty list included" do
        expect(rule("TST-CSO-INH", "C")).to have_attributes(statement: "Common.", force: "SHOULD", following_information: [])
      end

      it "removes the class when its entry says applicable: false, and only that class" do
        expect(rule("TST-CSO-OFF", "C")).to be_nil
        expect(rule("TST-CSO-OFF", "B")).to have_attributes(statement: "Common.")
      end

      it "adds a class the subset omits when its entry says applicable: true, still within the subset's paths" do
        expect(rule("TST-CSO-ADD", "D")).to have_attributes(statement: "Class D.", force: "MAY")
        expect(rule("TST-CSO-ADD", "D", path: "Agency")).to be_nil
        expect(rule("TST-CSO-ADD", "B")).to have_attributes(statement: "Common.")
      end

      it "leaves out a class the subset names when no statement resolves for it" do
        expect(rule("TST-CSO-NON", "B")).to have_attributes(statement: "Class B only.", force: "MUST")
        expect(rule("TST-CSO-NON", "C")).to be_nil
      end
    end

    # sparc-8rw — KSI force by class, on indicators written for each case.
    describe ".ksi_force_by_class" do
      def forces(indicator) = described_class.ksi_force_by_class(indicator)

      it "gives every class the common force when the indicator has no class entries" do
        expect(forces("statement" => "S.", "force" => "MUST")).to eq("A" => "MUST", "B" => "MUST", "C" => "MUST", "D" => "MUST")
      end

      it "inherits the common force for a class entry that gives no force" do
        expect(forces("statement" => "S.", "force" => "MUST", "varies_by_class" => { "b" => { "statement" => "B." } }))
          .to eq("A" => "MUST", "B" => "MUST", "C" => "MUST", "D" => "MUST")
      end

      it "takes a class entry's force over the common one, for that class only" do
        expect(forces("statement" => "S.", "force" => "MUST", "varies_by_class" => { "a" => { "force" => "MAY" } }))
          .to eq("A" => "MAY", "B" => "MUST", "C" => "MUST", "D" => "MUST")
      end

      it "leaves a class without force when neither the class nor the indicator gives one, never another class's" do
        expect(forces("statement" => "S.", "varies_by_class" => { "b" => { "force" => "MAY" } })).to eq("B" => "MAY")
      end
    end
  end
end
