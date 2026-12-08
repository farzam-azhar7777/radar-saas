require "test_helper"

# Examples of My Work kept showing the same few projects: a fixed order, ties
# broken by file position, and nothing knew what the last proposals had shown.
class ExampleRotationTest < ActiveSupport::TestCase
  def posting = JobPosting.new(upwork_id: "rot1", title: "Rails developer for a Stripe marketplace",
                               description: "Marketplace payouts with Stripe Connect, built in Rails.")

  def entry(name, tags) = { "name" => name, "file" => "#{name.downcase}.yml", "tags" => tags, "relevance" => [] }

  def link(name, url = "https://#{name.downcase}.example.com") =
    CareerData::ProjectLink.new(name: name, aliases: [ name ], url: url, access: nil, link_type: "product")

  setup do
    entries = [ entry("Butler", %w[rails stripe marketplace]), entry("Teach", %w[rails stripe marketplace]),
                entry("Yogi", %w[rails]), entry("Poems", %w[python poetry]) ]
    links = [ link("Butler"), link("Teach"), link("Yogi"), link("Nexa", nil) ]
    CareerData.instance.define_singleton_method(:index_entries) { entries }
    CareerData.instance.define_singleton_method(:project_links) { links }
  end

  teardown { CareerData.reload! }

  def candidates(seed, shown: []) = CareerData.instance.example_candidates(shown: shown, random: Random.new(seed))

  def first_ranked(seed, shown: []) = CareerData.instance.ranked_for(posting, shown: shown, random: Random.new(seed)).first.first["name"]

  test "every linked project is a candidate, each with how often recent proposals named it" do
    picks = candidates(1, shown: %w[Butler Butler Yogi]).to_h { |link, times| [ link.name, times ] }
    assert_equal({ "Butler" => 2, "Teach" => 0, "Yogi" => 1 }, picks)
  end

  test "the candidates come in a different order from one proposal to the next" do
    orders = (1..10).map { |seed| candidates(seed).map { |link, _| link.name } }.uniq
    assert_operator orders.size, :>, 1
  end

  test "close matches change places among the full project files" do
    assert_equal %w[Butler Teach], (1..30).map { |seed| first_ranked(seed) }.uniq.sort
  end

  test "a project recent proposals kept naming moves back" do
    assert_equal [ "Teach" ], (1..30).map { |seed| first_ranked(seed, shown: %w[Butler Butler Butler]) }.uniq
  end

  test "a clear best match still leads however often it was shown" do
    entries = [ entry("Butler", %w[stripe-connect marketplace payouts rails stripe]), entry("Yogi", %w[rails]) ]
    CareerData.instance.define_singleton_method(:index_entries) { entries }
    assert_equal [ "Butler" ], (1..20).map { |seed| first_ranked(seed, shown: %w[Butler]) }.uniq
  end

  test "the planner sees the candidates and what recent proposals named" do
    other = JobPosting.create!(upwork_id: "rot-#{SecureRandom.hex(3)}", title: "Earlier", status: "matched", score: 80)
    other.proposals.create!(version: 1, body: "On Butler I built the payouts.", generated_at: Time.current)

    assert_includes ProposalCheck.recent_projects(posting), "Butler"
    prompt = ProposalPlan.new(posting, shape: { signals: [], words: 20..400, key: "B", name: "x", inline_questions: [] }).send(:prompt)
    assert_includes prompt, "EXAMPLES OF MY WORK CANDIDATES"
    assert_includes prompt, "- Butler (named in 1 of the last #{ProposalCheck::RECENT_EXAMPLES})"
    assert_includes prompt, "- Teach (not in the last proposals)"
    assert_not_includes prompt, "- Nexa"
  end

  # Live proposals are written in one pass, not planned, so the writer's own
  # prompt has to carry the same counts.
  test "the one-pass writer sees the same counts, with unlinked projects after" do
    earlier = JobPosting.create!(upwork_id: "rot-#{SecureRandom.hex(3)}", title: "Earlier", status: "matched", score: 80)
    earlier.proposals.create!(version: 1, body: "On Teach I built the payouts.", generated_at: Time.current)
    post = JobPosting.create!(upwork_id: "rot-#{SecureRandom.hex(3)}", title: "Rails marketplace", description: "Stripe payouts.",
                              status: "matched", score: 80)

    prompt = ProposalGenerator.new(post).send(:prompt, ProposalArchetype.new(post).call)
    assert_includes prompt, "- Teach (#{UnicodeBold.sans('Teach')}): See more at: https://teach.example.com [named in 1 of the last #{ProposalCheck::RECENT_EXAMPLES}]"
    assert_includes prompt, "- Butler (#{UnicodeBold.sans('Butler')}): See more at: https://butler.example.com [not in the last proposals]"
    assert_operator prompt.index("- Nexa"), :>, prompt.index("- Butler")
  end
end
