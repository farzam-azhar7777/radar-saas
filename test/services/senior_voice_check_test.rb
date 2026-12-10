require "test_helper"

# The structural half of the seniority rules: what a machine can see. Tone,
# figures of speech and judgment are the spec's and the writer's job.
class SeniorVoiceCheckTest < ActiveSupport::TestCase
  SHAPE = { key: "B", name: "Established client", words: 20..400, max_characters: 5000 }.freeze

  def posting = JobPosting.new(upwork_id: "s1", title: "Billing platform engineer",
                               description: "Multi-tenant billing on Rails with Postgres, Sidekiq, Stripe and Redis. Webhook retries create duplicate invoices.")

  def check(body) = ProposalCheck.call(body, archetype: SHAPE, posting: posting)

  def opening = "Duplicate invoices from webhook retries are the problem Ledgerline solved for its tenants. "

  def filler = (%w[word] * 120).join(" ")

  def link = "See more at: https://ledgerline.example.com/"

  def failing(body) = check(body)[:failures]

  test "a confidentiality reason the project files do not give is invented" do
    assert failing(opening + link + " Fieldkit is under NDA. " + filler).any? { |f| f.include?("Never invent a confidentiality restriction") }
  end

  test "a link without a type is flagged for review, the obvious types are read from the url" do
    assert_equal "repository", CareerData.link_type_for("https://github.com/someone/thing", "")
    assert_nil CareerData.link_type_for("https://acme.example.com/", "")
    assert_equal "company", CareerData.link_type_for("https://acme.example.com/", "company")

    plain = CareerData::ProjectLink.new(name: "Acme", aliases: [ "Acme" ], url: "https://acme.example.com/", access: nil, link_type: nil)
    CareerData.instance.define_singleton_method(:project_links) { [ plain ] }
    assert check("Acme handled billing (See more at: https://acme.example.com/). " + filler)[:notes].any? { |n| n.include?("Set \"What the link is\" in Knowledge") }
  ensure
    CareerData.reload!
  end
end
