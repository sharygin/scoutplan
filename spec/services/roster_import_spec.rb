# frozen_string_literal: true

require "rails_helper"

RSpec.describe RosterImport do
  let(:unit) { FactoryBot.create(:unit) }

  def member(first, last, email: nil, type: "adult", bsa: nil, phone: nil, **attrs)
    user = FactoryBot.create(:user, first_name: first, last_name: last, phone: phone, bsa_member_id: bsa,
      email: email || "#{first.downcase}.#{last.downcase}@example.com")
    FactoryBot.create(:member, unit: unit, user: user, email: user.email, member_type: type, **attrs)
  end

  def import(csv, **options)
    described_class.new(unit, csv, **options)
  end

  def plan(import, line)
    import.plans.find { |p| p.line == line }
  end

  describe "column matching" do
    it "recognises our own headings and common ones from other platforms" do
      csv = "BSA Member ID,First Name,Last Name,Nick Name,E-mail,Home Phone,Member Type,Status,Patrol,Den,Position\n"
      fields = import(csv + "1,A,B,,,,,,,,\n").columns.map { |c| c[:field] }

      expect(fields).to eq %w[member_id first_name last_name nickname email phone member_type status tags tags] + [nil]
    end

    it "needs first and last names" do
      expect(import("Email\na@example.com\n").mapping_errors).to include("Choose the columns with first and last names.")
    end

    it "won't take one field from two columns" do
      errors = import("First,Last,Email\nA,B,c@example.com\n", mapping: {0 => "first_name", 1 => "first_name"})
        .mapping_errors

      expect(errors).to include("First name is chosen for more than one column.")
    end

    it "splits a Last, First name column" do
      plans = import("Name\n\"Rivera, Dana\"\nSam Rivera\n").plans

      expect(plans.map { |p| p.values.values_at("first_name", "last_name") }).to eq [%w[Dana Rivera], %w[Sam Rivera]]
    end

    it "guesses what adult/youth and status values mean" do
      csv = "First,Last,Type,Status\nA,B,Scout,Inactive\nC,D,Leader,Active\nE,F,Parent,Family & Friends\n"
      imp = import(csv)

      expect(imp.type_value_map).to eq("Scout" => "youth", "Leader" => "adult", "Parent" => "adult")
      expect(imp.status_value_map).to eq("Inactive" => "inactive", "Active" => "active",
        "Family & Friends" => "registered")
    end
  end

  describe "matching rows to members" do
    let!(:dana) { member("Dana", "Rivera", bsa: "127004512") }
    let!(:sam) { member("Sam", "Rivera", type: "youth") }

    it "matches a BSA ID, then a Scoutplan ID, then an email with the same first name" do
      csv = "Member ID,First,Last,Email\n127004512,Dana,Rivera,\nSP-#{sam.id},Sam,Rivera,\n" \
            "999,Dana,Rivera,dana.rivera@example.com\n"
      imp = import(csv)

      expect(plan(imp, 2).membership).to eq dana
      expect(plan(imp, 3).membership).to eq sam
      expect(plan(imp, 4)).to be_problem # same member as row 2
    end

    it "doesn't match an email whose first name differs" do
      imp = import("First,Last,Email,Type\nPat,Rivera,dana.rivera@example.com,adult\n")

      expect(plan(imp, 2)).to be_problem
      expect(plan(imp, 2).problem).to include("belongs to Dana Rivera")
    end

    it "leaves a scout's copy of a parent's email out, and suggests the link" do
      imp = import("First,Last,Email,Type\nRavi,Rivera,dana.rivera@example.com,Scout\n")

      expect(plan(imp, 2)).to be_new
      expect(plan(imp, 2).values).not_to have_key("email")
      expect(imp.link_suggestions(new_rows: ["r2"]).map { |s| [s.reason, s.parent_name] })
        .to include(["Same email", "Dana Rivera"])
    end
  end

  describe "changes to matched members" do
    let!(:lee) { member("Lee", "Chen", email: "lee@oldmail.com", bsa: "127004520") }

    it "fills blanks, and holds back overwrites" do
      csv = "Member ID,First,Last,Email,Phone\n127004520,Lee,Chen,lee.chen@example.com,503-555-0160\n"
      p = plan(import(csv), 2)

      expect(p).to be_overwrite
      expect(p.fills.map(&:field)).to eq ["phone"]
      expect(p.overwrites.map { |c| [c.field, c.from, c.to] }).to eq [["email", "lee@oldmail.com", "lee.chen@example.com"]]
    end

    it "sees phone formatting and letter case as unchanged" do
      lee.user.update!(phone: "503-555-0160")
      p = plan(import("Member ID,First,Last,Phone\n127004520,LEE,chen,(503) 555-0160\n"), 2)

      expect(p).to be_unchanged
    end

    it "leaves out a phone number that can't be real" do
      p = plan(import("Member ID,First,Last,Phone\n127004520,Lee,Chen,555-01\n"), 2)

      expect(p).to be_unchanged
      expect(p.warnings.first).to include("isn't a valid number")
    end

    it "treats added tags as filling a blank and a dropped tag as an overwrite" do
      lee.update!(tag_list: ["Hawk Patrol"])
      added = plan(import("Member ID,First,Last,Tags\n127004520,Lee,Chen,Hawk Patrol; Committee\n"), 2)
      dropped = plan(import("Member ID,First,Last,Tags\n127004520,Lee,Chen,Eagle Patrol\n"), 2)

      expect(added).to be_fill
      expect(dropped).to be_overwrite
    end

    it "applies blanks always, and overwrites only when ticked" do
      lee.update!(tag_list: ["Hawk Patrol"])
      csv = "Member ID,First,Last,Email,Phone,Tags\n127004520,Lee,Chen,lee.chen@example.com,503-555-0160,Eagle Patrol\n"

      import(csv).apply!
      lee.reload
      expect([lee.email, lee.phone, lee.tag_list]).to eq ["lee@oldmail.com", "+15035550160", ["Hawk Patrol"]]

      import(csv).apply!(overwrite_rows: ["r2"])
      lee.reload
      expect([lee.email, lee.tag_list]).to eq ["lee.chen@example.com", ["Eagle Patrol"]]
    end
  end

  describe "new members" do
    let!(:parent) { member("Lee", "Chen", bsa: "127004520") }

    it "creates the ticked ones, with the default status, and links parents named in the file" do
      csv = "Member ID,First,Last,Type,Tags,Parent IDs\n127031150,Jordan,Lee,youth,Eagle Patrol,127004520\n" \
            ",Priya,Shah,adult,,\n"
      imp = import(csv, default_status: "inactive")
      links = imp.link_suggestions(new_rows: ["r2"])
      expect(links.map { |l| [l.child_name, l.parent_name, l.checked] }).to eq [["Jordan Lee", "Lee Chen", true]]

      result = imp.apply!(new_rows: ["r2"], links: links.map(&:value))

      jordan = unit.memberships.joins(:user).find_by(users: {first_name: "Jordan"})
      expect(result).to include(created: 1, linked: 1)
      expect(jordan).to have_attributes(status: "inactive", role: "member", member_type: "youth",
        bsa_member_id: "127031150", tag_list: ["Eagle Patrol"])
      expect(jordan.parents).to eq [parent]
      expect(unit.memberships.joins(:user).where(users: {first_name: "Priya"})).to be_empty
    end

    it "skips a row with no last name" do
      expect(plan(import("First,Last\nPat,\n"), 2)).to be_problem
    end

    it "skips the second of two rows with one email" do
      imp = import("First,Last,Email\nJordan,Lee,j@example.com\nJo,Lee,j@example.com\n")

      expect(plan(imp, 3).problem).to eq "Same email as row 2 (Jordan Lee)."
    end
  end

  it "lists members missing from the file, without touching them" do
    anita = member("Anita", "Patel")
    imp = import("First,Last\nNew,Person\n")

    expect(imp.not_in_file).to eq [anita]
    imp.apply!(new_rows: ["r2"])
    expect(anita.reload).to be_status_active
  end

  it "suggests a parent with the same last name, unticked" do
    member("Grace", "Okafor")
    tobi = member("Tobi", "Okafor", type: "youth")
    imp = import("Member ID,First,Last\nSP-#{tobi.id},Tobi,Okafor\n")

    expect(imp.link_suggestions.map { |s| [s.reason, s.parent_name, s.checked] })
      .to eq [["Same last name", "Grace Okafor", false]]
  end
end
