# frozen_string_literal: true

require "spec_helper"

RSpec.describe SpecGuard::Vocabulary do
  subject(:vocabulary) { described_class.new({ %w[sales brief] => %w[offer] }) }

  {
    "sales_brief_path" => "offer_path",
    "the sales brief" => "the offer",
    "sales-brief" => "offer",
    "SalesBriefPolicy" => "OfferPolicy",
    "Sales brief sent" => "Offer sent",
    "SALES_BRIEF_LIMIT" => "OFFER_LIMIT",
    "presales briefing" => "presales briefing"
  }.each do |was, now|
    it("turns “#{was}” into “#{now}”") { expect(vocabulary.translate(was)).to eq(now) }
  end

  it "explains a text in which only some of the words are new, and not one in which an old word is back" do
    expect(vocabulary.explains?("a sales brief, a sales brief", "a sales brief, an offer")).to be(false)
    expect(vocabulary.explains?("one sales brief, one sales brief", "one sales brief, one offer")).to be(true)
    expect(vocabulary.explains?("one offer", "one sales brief")).to be(false)
  end

  it "takes words that changed places for the same, and follows one that was renamed to another old one" do
    swapped = described_class.new({ %w[brief] => %w[offer], %w[offer] => %w[brief] })
    chained = described_class.new({ %w[brief] => %w[offer], %w[offer] => %w[quote] })

    expect(swapped.explains?("brief, then offer", "offer, then brief")).to be(true)
    expect(chained.explains?("brief, then offer", "offer, then quote")).to be(true)
    expect(chained.explains?("brief, then offer", "quote, then quote")).to be(false)
  end
end
