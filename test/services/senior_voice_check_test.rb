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

  def link = "Live product: https://ledgerline.example.com/"

  def failing(body) = check(body)[:failures]

  test "an opening carried by a superlative or a claim about their industry is sent back" do
    [ "Ledgerline is the closest thing to your billing platform I have built. ",
      "Most startups get duplicate invoices wrong, and Ledgerline fixed exactly that. " ].each do |hook|
      assert failing(hook + link + " " + filler).any? { |f| f.start_with?("The opening leans on") }, hook
    end
    assert_empty failing(opening + link + " " + filler).grep(/leans on/)
  end

  test "a sentence that strings the post's tools together is keyword matching" do
    run = "I work daily with Rails, Postgres, Sidekiq, Stripe and Redis. "
    assert failing(opening + run + link + " " + filler).any? { |f| f.include?("strings the post's tools together") }
    assert_empty failing(opening + "The retries ran on Sidekiq and the charges on Stripe. " + link + " " + filler).grep(/strings/)
  end

  test "Examples of My Work gives a project the letter explained its name and labelled link only" do
    letter = opening + "It ran for three years. " + filler + "\n\nExamples of My Work\n\n"
    repeat = letter + "Ledgerline - Multi-tenant Rails billing platform that stopped duplicate invoices for every tenant.\n#{link}\n\nRegards,\nFarzam"
    assert failing(repeat).any? { |f| f.include?("describes Ledgerline again") }
    assert_empty failing(letter + "Ledgerline\n#{link}\n\nRegards,\nFarzam").grep(/again/)
  end

  test "a project link carries its label" do
    assert failing(opening + "https://ledgerline.example.com/ " + filler).any? { |f| f.include?("\"Live product: https://ledgerline.example.com/\"") }
  end

  test "a confidentiality reason the project files do not give is invented" do
    assert failing(opening + link + " Fieldkit is under NDA. " + filler).any? { |f| f.include?("Never invent a confidentiality restriction") }
  end

  test "a link without a type is labelled Website and flagged for review, the obvious types are read from the url" do
    assert_equal "repository", CareerData.link_type_for("https://github.com/someone/thing", "")
    assert_nil CareerData.link_type_for("https://acme.example.com/", "")
    assert_equal "company", CareerData.link_type_for("https://acme.example.com/", "company")

    plain = CareerData::ProjectLink.new(name: "Acme", aliases: [ "Acme" ], url: "https://acme.example.com/", access: nil, link_type: nil)
    assert_equal "Website", plain.label
    CareerData.instance.define_singleton_method(:project_links) { [ plain ] }
    assert check("Acme handled billing (Website: https://acme.example.com/). " + filler)[:notes].any? { |n| n.include?("Set \"What the link is\" in Knowledge") }
  ensure
    CareerData.reload!
  end
end
