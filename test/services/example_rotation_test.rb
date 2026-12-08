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
    entries = [ entry("Butler", %w[rails stripe marketplace]), entry("Yogi", %w[rails stripe]),
                entry("Teach", %w[rails stripe marketplace]), entry("Nexa", %w[rails marketplace stripe]),
                entry("Poems", %w[python poetry]) ]
    links = [ link("Butler"), link("Yogi"), link("Teach"), link("Nexa", nil), link("Poems") ]
    CareerData.instance.define_singleton_method(:index_entries) { entries }
    CareerData.instance.define_singleton_method(:project_links) { links }
  end

  teardown { CareerData.reload! }

  def candidates(seed, shown: []) = CareerData.instance.example_candidates(posting, shown: shown, random: Random.new(seed)).map(&:name)

  test "only linked projects that fit the post are offered" do
    names = candidates(1)
    assert_equal %w[Butler Teach Yogi].sort, names.sort
  end

  test "close matches change order from one proposal to the next" do
    firsts = (1..30).map { |seed| candidates(seed).first }.uniq
    assert_equal %w[Butler Teach].sort, firsts.sort
  end

  test "a project the last proposals kept showing moves back" do
    firsts = (1..30).map { |seed| candidates(seed, shown: %w[Butler Butler Butler]).first }
    assert_equal [ "Teach" ], firsts.uniq
  end

  test "a clear best match still leads however often it was shown" do
    CareerData.instance.define_singleton_method(:index_entries) do
      [ { "name" => "Butler", "file" => "b.yml", "tags" => %w[stripe-connect marketplace payouts], "relevance" => [] },
        { "name" => "Yogi", "file" => "y.yml", "tags" => %w[rails], "relevance" => [] },
        { "name" => "Teach", "file" => "t.yml", "tags" => %w[rails], "relevance" => [] } ]
    end
    assert_equal [ "Butler" ], (1..20).map { |seed| candidates(seed, shown: %w[Butler]).first }.uniq
  end

  test "the planner is given the order, and what recent proposals named counts" do
    other = JobPosting.create!(upwork_id: "rot-#{SecureRandom.hex(3)}", title: "Earlier", status: "matched", score: 80)
    other.proposals.create!(version: 1, body: "On Butler I built the payouts.", generated_at: Time.current)
    links = [ link("Butler"), link("Yogi"), link("Teach") ]
    CareerData.instance.define_singleton_method(:project_links) { links }

    assert_includes ProposalCheck.recent_projects(posting), "Butler"
    prompt = ProposalPlan.new(posting, shape: { signals: [], words: 20..400, key: "B", name: "x", inline_questions: [] }).send(:prompt)
    assert_includes prompt, "EXAMPLES OF MY WORK ORDER"
    assert_match(/^- (Butler|Teach|Yogi)$/, prompt)
  end
end
