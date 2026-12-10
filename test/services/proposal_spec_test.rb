require "test_helper"

class ProposalSpecTest < ActiveSupport::TestCase
  test "every placeholder is filled" do
    text = ProposalSpec.render
    assert_no_match(/\{\{\w+\}\}/, text)
  end

  test "someone else's spec carries their name and signature, and none of Farzam's facts" do
    text = ProposalSpec.render(Profile.new(full_name: "Ada Lovelace", signature: "Best regards,\nAda L."))

    %w[Farzam Surge 842 acts_as_tenant].each { |t| assert_not_includes text, t }
    assert_includes text, "the hardest concrete thing\n  Ada has for this job"
    assert_includes text, "Best regards,\nAda L."
  end

  # The rule his sent proposals were written with, and the one the client-first
  # opening replaced on 2026-12-02 until he asked for it back.
  test "the opening leads with a real project and its sharpest detail" do
    assert_includes ProposalSpec.opening_model, "a real project and its sharpest detail"
    assert_includes ProposalSpec.render.squish, "no restating the post back at them"
  end

  test "letters are 120 to 220 words, every Examples entry in the first person" do
    text = ProposalSpec.render
    assert_includes text, "**Length: 120 to 220 words.**"
    assert_includes text, "what it does and what I built"
  end

  test "the planner still receives the letter and project sections" do
    plan = ProposalPlan.new(JobPosting.new(title: "t", description: "d"), shape: { signals: [], words: 100..200, key: "B", name: "x", inline_questions: [] })
    assert_includes plan.send(:spec), "## Choose the projects"
    assert_includes plan.send(:spec), "## The letter"
  end

  test "the rewriter still receives the voice section" do
    assert_includes ProposalSpec.section("Voice"), "Hyphens. Never em dashes"
  end
end
