require "test_helper"

# Examples of My Work in the Pitchsmith format: a bold name, what it is and what
# was built, the stack and the link, for every project that maps to the post.
class PitchsmithExamplesTest < ActiveSupport::TestCase
  SHAPE = { key: "B", name: "Established client", words: 20..400, max_characters: 1_200 }.freeze

  def posting = JobPosting.new(upwork_id: "px1", title: "Billing platform engineer",
                               description: "Multi-tenant billing on Rails. Webhook retries create duplicate invoices.")

  def check(body) = ProposalCheck.call(body, archetype: SHAPE, posting: posting)

  def failing(body) = check(body)[:failures]

  def letter = "Duplicate invoices from webhook retries are the problem Ledgerline solved for its tenants. " + (%w[word] * 120).join(" ")

  def entry(name, blurb, url) = "#{UnicodeBold.sans(name)} - #{blurb}\nStack included: Ruby on Rails, PostgreSQL\nSee more at: #{url}"

  def proposal(*entries) = "#{letter}\n\n#{UnicodeBold.sans('Examples of My Work')}\n\n#{entries.join("\n\n")}\n\nRegards,\nFarzam"

  def ledgerline(blurb = "Multi-tenant billing SaaS where I owned the invoicing service.") = entry("Ledgerline", blurb, "https://ledgerline.example.com/")

  def projects(*links)
    CareerData.instance.define_singleton_method(:project_links) { links }
  end

  def project(name, url:, link_type: "product") = CareerData::ProjectLink.new(name: name, aliases: [ name ], url: url, access: nil, link_type: link_type)

  teardown { CareerData.reload! }

  test "a project the letter explained gets a full entry that says something new" do
    assert_empty failing(proposal(ledgerline))
  end

  test "an entry that repeats the letter's wording is sent back" do
    repeat = ledgerline("Duplicate invoices from webhook retries are what it fixed.")
    assert failing(proposal(repeat)).any? { |f| f.include?("repeats the letter's wording for Ledgerline") }
  end

  test "bold names count as the project, so a block without the link is still caught" do
    body = proposal("#{UnicodeBold.sans('Ledgerline')} - Multi-tenant billing SaaS.\nStack included: Ruby on Rails")
    assert failing(body).any? { |f| f.include?("Ledgerline: See more at: https://ledgerline.example.com/") }
  end

  test "Examples of My Work has no project cap, the letter still does" do
    names = %w[Alpha Beta Gamma Delta Epsilon]
    projects(*names.map { |n| project(n, url: "https://#{n.downcase}.example.com") })

    entries = names.map { |n| entry(n, "A #{n} product where I built the billing.", "https://#{n.downcase}.example.com") }
    assert_empty failing(proposal(*entries)).grep(/names \d+ projects/)
    assert failing("#{names.join(', ')}. #{proposal}").any? { |f| f.include?("The letter names 5 projects") }
  end

  test "a project with no public link is left out of Examples of My Work" do
    projects(project("Ledgerline", url: "https://ledgerline.example.com/"),
             CareerData::ProjectLink.new(name: "Fieldkit", aliases: [ "Fieldkit" ], url: nil, access: "Internal tool", link_type: nil))

    listed = "#{UnicodeBold.sans('Fieldkit')} - Dispatch tool for a field-service company.\nStack included: Ruby on Rails"
    assert failing(proposal(ledgerline, listed)).any? { |f| f.include?("lists Fieldkit with no public link") }
    assert_empty failing("Fieldkit handled dispatch. " + proposal(ledgerline)).grep(/no public link/)
  end

  test "a client's company website is called that where it is linked" do
    projects(project("WinAd", url: "https://winthrop.example.com", link_type: "company"))

    silent = entry("WinAd", "Ad intelligence platform where I led the backend.", "https://winthrop.example.com")
    told = entry("WinAd", "Ad intelligence platform where I led the backend; the link is the client's company website.", "https://winthrop.example.com")
    assert failing(proposal(silent)).any? { |f| f.include?("WinAd links to the client's company website") }
    assert_empty failing(proposal(told)).grep(/company website/)
  end

  test "the read-in-full cap leaves Examples of My Work out, Upwork's limit does not" do
    entries = 6.times.map { |i| entry("Ledgerline", "Billing product number #{i} with its own invoicing work.", "https://ledgerline.example.com/") }
    assert_empty failing(proposal(*entries)).grep(/read in full/)
    assert failing("#{'word ' * 300}#{proposal}").any? { |f| f.include?("before Examples of My Work") }
  end

  test "the writer is given the bold name and the link as See more at" do
    projects(project("WinAd", url: "https://winthrop.example.com", link_type: "company"))
    lines = ProposalGenerator.new(posting).send(:project_links)
    assert_includes lines, "- WinAd (#{UnicodeBold.sans('WinAd')}): See more at: https://winthrop.example.com " \
                           "(the client's company website, not the product: say so in the entry) [not in the last proposals]"
  end

  test "a blank line inside an entry is closed up" do
    part = ProposalSectioner::Section.new(label: "Examples", role: "portfolio",
                                          body: "GetButler - Marketplace.\nStack included: Rails\n\nSee more at: https://app.getbutler.com/")
    assert_equal "GetButler - Marketplace.\nStack included: Rails\nSee more at: https://app.getbutler.com/",
                 ProposalAutofix.call([ part ]).sections.first.body
  end
end
