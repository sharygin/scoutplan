# frozen_string_literal: true

require "rails_helper"

describe "roster import and export", type: :request do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:plain_member) { FactoryBot.create(:member, unit: unit) }
  let(:base) { "/u/#{unit.to_param}/members" }

  def upload(csv)
    file = Rack::Test::UploadedFile.new(StringIO.new(csv), "text/csv", original_filename: "roster.csv")
    post "#{base}/import/match", params: {roster_file: file}
  end

  def state(csv, **extra)
    {csv: Base64.strict_encode64(csv), filename: "roster.csv", default_status: "active"}.merge(extra)
  end

  describe "for an admin" do
    before { login_as(admin.user, scope: :user) }

    it "links to it from the Members page" do
      get base

      expect(response.body).to include("#{base}/import")
      expect(response.body).to include("Import / export")
    end

    it "downloads the roster with a Member ID for everyone" do
      admin.user.update!(bsa_member_id: "127004512")
      scout = FactoryBot.create(:member, :youth, unit: unit, status: "registered", tag_list: ["Hawk Patrol"])
      MemberRelationship.create!(parent_unit_membership: admin, child_unit_membership: scout)

      get "#{base}/export.csv"

      rows = CSV.parse(response.body)
      expect(rows.first).to eq RosterExport::HEADERS
      scout_row = rows.find { |row| row[0] == "SP-#{scout.id}" }
      expect(scout_row.values_at(6, 7, 8, 9)).to eq ["youth", "Family & Friends", "Hawk Patrol", "127004512"]
      expect(rows.flatten).to include("127004512")
    end

    it "walks through matching, review and family links before importing" do
      csv = "First Name,Last Name,Member Type,BSA Member ID,Parent IDs\nJordan,Lee,Scout,127031150,SP-#{admin.id}\n"

      upload(csv)
      expect(response.body).to include("Match columns", "recognized", "Scout → ")

      post "#{base}/import/review", params: state(csv, mapping: {0 => "first_name", 1 => "last_name",
                                                                 2 => "member_type", 3 => "member_id",
                                                                 4 => "parent_ids"})
      expect(response.body).to include("New members · 1", "Jordan Lee")

      post "#{base}/import/links", params: state(csv, new_rows: ["r2"], reviewed: "1")
      expect(response.body).to include("is the child of", "Parent ID in file", "1 new member")

      expect do
        post "#{base}/import", params: state(csv, new_rows: ["r2"], links: ["r2:m#{admin.id}"])
      end.to change { unit.memberships.count }.by(1)

      expect(response).to redirect_to(base)
      jordan = unit.memberships.order(:id).last
      expect(jordan.parents).to eq [admin]
      expect(flash[:notice]).to eq "Roster imported: 1 new member added and 1 family link added."
    end

    it "asks before saving ticked overwrites" do
      csv = "Member ID,First,Last,Status\nSP-#{plain_member.id},#{plain_member.first_name},#{plain_member.last_name},Inactive\n"

      post "#{base}/import/links", params: state(csv, overwrite_rows: ["r2"], reviewed: "1")

      expect(response.body).to include('data-turbo-confirm="Overwrite details for 1 member?"')
    end

    it "sends a file it can't read back to the start" do
      upload("")

      expect(response).to redirect_to("#{base}/import")
      expect(flash[:alert]).to eq "Choose a CSV file to upload."
    end

    it "won't review without name columns" do
      csv = "Email\na@example.com\n"

      post "#{base}/import/review", params: state(csv, mapping: {0 => "email"})

      expect(response).to have_http_status(:unprocessable_entity)
      expect(response.body).to include("Choose the columns with first and last names.")
    end
  end

  describe "for anyone else" do
    it "keeps the roster from a plain member" do
      login_as(plain_member.user, scope: :user)

      get "#{base}/export.csv"
      expect(response.body).not_to include(plain_member.email)

      get base
      expect(response.body).not_to include("#{base}/import")
    end

    it "keeps an admin of another unit out" do
      other_admin = FactoryBot.create(:member, :admin)
      login_as(other_admin.user, scope: :user)

      get "#{base}/export.csv"

      expect(response.body).not_to include(admin.email)
    end
  end
end
