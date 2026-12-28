# frozen_string_literal: true

require "rails_helper"

describe "attaching files to a message", type: :feature, js: true do
  let(:unit) { FactoryBot.create(:unit) }
  let(:admin) { FactoryBot.create(:member, :admin, unit: unit) }
  let(:files) { %w[gear.txt map.txt].map { |name| File.join(@dir, name).tap { |path| File.write(path, name) } } }

  around do |example|
    Dir.mktmpdir do |dir|
      @dir = dir
      example.run
    end
  end

  before do
    Flipper.enable(:messages)
    login_as(admin.user, scope: :user)
    visit new_unit_message_path(unit)
    expect(page).to have_button("Send Message", disabled: true)
    # recipients come from the address book, which isn't what's tested here
    page.execute_script(<<~JS, admin.id)
      const recipient = document.createElement("div")
      recipient.className = "recipient"
      recipient.innerHTML = `<input type="hidden" name="message[message_recipients_keys][]" value="${arguments[0]}">`
      document.querySelector("[data-message-form-target=recipientList]").prepend(recipient)
    JS
    expect(page).to have_button("Send Message")
  end

  def slow_uploads
    allow(ActiveStorage::Blob).to receive(:create_and_upload!).and_wrap_original do |upload, **options|
      sleep 1
      upload.call(**options)
    end
  end

  it "waits for every file before the message can be sent, then sends them with it" do
    slow_uploads
    attach_file "files", files.first, make_visible: true
    attach_file "files", files.last, make_visible: true

    expect(page).to have_css(".pending-upload", count: 2)
    expect(page).to have_button("Send Message", disabled: true)
    expect(page).to have_css(".attachment-candidate", count: 2, wait: 10)
    expect(page).to have_no_css(".pending-upload")

    click_button "Send Message"
    expect(page).to have_no_text("Write a Message")
    expect(unit.messages.sole.attachments.map { |file| file.filename.to_s }).to eq(%w[gear.txt map.txt])
  end

  it "keeps a file that couldn't be uploaded in view until it's removed" do
    allow(ActiveStorage::Blob).to receive(:create_and_upload!).and_raise(ActiveStorage::IntegrityError)
    attach_file "files", files.first, make_visible: true

    expect(page).to have_text("Couldn’t be attached")
    expect(page).to have_button("Send Message", disabled: true)
    find("button[title='Remove']").trigger("click")
    expect(page).to have_button("Send Message")
    expect(page).to have_no_text("gear.txt")
  end
end
