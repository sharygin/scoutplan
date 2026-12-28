# frozen_string_literal: true

require "rails_helper"

RSpec.describe "Document library downloads", type: :request do
  let(:unit) { FactoryBot.create(:unit) }

  def document(name, content, **details)
    unit.documents.create!(file: {io: StringIO.new(content), filename: name}, **details)
  end

  def open_link(doc)
    get shared_document_path(doc.share_token)
    get response.location
    response.headers["Content-Disposition"]
  end

  it "opens for anyone with the link, under the document's title" do
    expect(open_link(document("bor.txt", "Questions", title: "Board of Review"))).to include("attachment", "Board of Review.txt")
    expect(response.body).to eq("Questions")
  end

  it "opens whatever the document's settings" do
    expect(open_link(document("a.txt", "x", adults_only: true, expires_on: Date.current - 1))).to be_present
  end

  it "opens PDFs in the browser, but never a web page" do
    expect(open_link(document("a.pdf", "%PDF-1.4"))).to start_with("inline")
    expect(open_link(document("a.html", "<html><script>1</script></html>"))).to start_with("attachment")
  end

  it "finds nothing for a wrong link, a document's number, or once it's deleted" do
    doc = document("a.txt", "x")
    tokens = ["nope", doc.id, doc.share_token]
    doc.destroy!
    expect(tokens.map { |token| get shared_document_path(token) }).to all(eq(404))
  end

  it "never opens what's attached to an RSVP or an event" do
    form = document("form.pdf", "%PDF-1.4")
    form.update_columns(documentable_type: "EventRsvp")
    expect(get(shared_document_path(form.share_token))).to eq(404)
  end

  it "still opens links copied before documents had their own" do
    get rails_blob_path(document("a.txt", "x").file, only_path: true)
    expect(response.location).to include("/rails/active_storage/disk/")
  end
end
