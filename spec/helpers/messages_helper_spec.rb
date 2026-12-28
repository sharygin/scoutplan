# frozen_string_literal: true

require "rails_helper"

RSpec.describe MessagesHelper, type: :helper do
  def body(html)
    ActionText::RichText.new(name: "body", body: html)
  end

  it "keeps links' addresses in a plain-text email" do
    html = %(<div>Two:</div><ul><li><a href="https://x.org/a?b=1&amp;c=2">Q &amp; A</a></li><li><a href="https://x.org/d">https://x.org/d</a></li></ul>)
    expect(helper.plain_text_with_links(body(html))).to eq("Two:\n• Q & A: https://x.org/a?b=1&c=2\n• https://x.org/d")
    expect(helper.plain_text_with_links(body(nil))).to eq("")
  end
end
