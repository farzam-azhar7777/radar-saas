require "test_helper"

class CommercialProposalTest < ActiveSupport::TestCase
  SHAPE = { key: "B", name: "Established client", words: 20..400, max_characters: 5000 }.freeze

  def posting = JobPosting.new(upwork_id: "c1", title: "Billing platform engineer",
                               description: "We run a multi-tenant billing platform and webhook retries create duplicate invoices. " * 8)

  def check(body) = ProposalCheck.call(body, archetype: SHAPE, posting: posting)

  def opening = "Duplicate invoices from webhook retries are the problem Ledgerline solved for its tenants (See more at: https://ledgerline.example.com/). "

  def filler = (%w[word] * 120).join(" ")

  test "a client-first opening that names their problem passes, with the project and its link" do
    assert_equal [], check(opening + filler)[:failures]
  end

  test "an opening that names nothing from the post or the work is rejected" do
    assert check("I can help you with this and would like to talk. " + filler)[:failures].any? { |f| f.include?("nothing specific") }
  end

  test "implementation internals in the letter are sent back, one is fine" do
    internals = "Every call has three retries and a 180 second timeout, walking fifteen explicit statuses in DataIngestion::Item. "
    assert check(opening + internals + filler)[:failures].any? { |f| f.start_with?("The letter carries implementation internals") }
    assert_empty check(opening + "It retried safely, with three retries. " + filler)[:failures].grep(/internals/)
  end

  test "a project named without its link is sent back with the link to use" do
    failures = check("Duplicate invoices are what Ledgerline fixed. " + filler)[:failures]
    assert_includes failures.join, "Ledgerline: See more at: https://ledgerline.example.com/"
  end

  test "a link that is not in the career files is rejected" do
    failures = check(opening + "Demo: https://ledgerline-demo.example.com " + filler)[:failures]
    assert failures.any? { |f| f.include?("ledgerline-demo.example.com, which is not in the career files") }
  end

  test "a project with a documented access note needs no link, one with neither is flagged to the person" do
    assert_equal [], check(opening + "Fieldkit, an internal tool, did the dispatch side. " + filler)[:notes].grep(/no public link/)

    File.write(Radar.career_path.join("projects", "quietly.yml"), "name: Quietly\n")
    index = YAML.safe_load_file(Radar.career_path.join("projects", "_index.yml"))
    index["projects"] << { "file" => "quietly.yml", "name" => "Quietly" }
    File.write(Radar.career_path.join("projects", "_index.yml"), index.to_yaml)
    CareerData.reload!

    notes = check(opening + "Quietly handled the reminders. " + filler)[:notes]
    assert_includes notes, "Quietly has no public link and no note on why. Add the link, or why it is private, in Knowledge so the next proposal can say so."
  ensure
    install_career_fixture!
  end

  test "naming every project is an evidence dump" do
    body = opening + "Fieldkit too. " + "Like Ledgerline and Fieldkit, Ledgerline again. " + filler
    assert_empty check(body)[:failures].grep(/names \d+ projects/)

    many = %w[Alpha Beta Gamma Delta].map { |n| CareerData::ProjectLink.new(name: n, aliases: [ n ], url: nil, access: "private", link_type: nil) }
    CareerData.instance.define_singleton_method(:project_links) { many }
    assert check(opening + "Alpha, Beta, Gamma and Delta. " + filler)[:failures].any? { |f| f.include?("names 4 projects") }
  ensure
    CareerData.reload!
  end

  test "the letter does not talk the client out of hiring" do
    [ "I'm not a penetration tester and won't claim to be.", "Mentoring at team scale is the part I'd be growing into.",
      "If 30 hours is short of that, say so now." ].each do |line|
      assert check(opening + line + " " + filler)[:failures].any? { |f| f.include?("talks the client out of hiring") }, line
    end
  end

  test "the writer gets every project's link or access note, and its pitch plan is kept for the person" do
    reply = "PITCH:\nHiring for: invoices that stay correct.\nKept for the interview: the retry design.\n\n```\n=== Opening | letter ===\n#{opening}\n```"
    with_claude(reply) do |calls|
      result = ProposalGenerator.call(JobPosting.create!(upwork_id: SecureRandom.hex(4), title: "Billing", description: posting.description))
      prompt = calls.first[:prompt]

      assert_includes prompt, "- Ledgerline (𝗟𝗲𝗱𝗴𝗲𝗿𝗹𝗶𝗻𝗲): See more at: https://ledgerline.example.com/"
      assert_includes prompt, "- Fieldkit (𝗙𝗶𝗲𝗹𝗱𝗸𝗶𝘁): no public link (Internal tool for a field-service company, not publicly accessible); it may be named in the letter, never listed in Examples of My Work"
      assert_includes prompt, "write PITCH"
      assert_equal "Hiring for: invoices that stay correct.\nKept for the interview: the retry design.", result.meta["pitch"]
      assert_not_includes result.body, "PITCH"
      assert_not_includes prompt, "Loom video"
    end
  end

  test "a post that requires a Loom video tells the writer to acknowledge it, never to describe it" do
    with_claude("```\n=== Opening | letter ===\n#{opening}\n```") do |calls|
      ProposalGenerator.call(JobPosting.create!(upwork_id: SecureRandom.hex(4), title: "Billing",
                                                description: posting.description + " Proposals without a Loom video are ignored."))
      assert_includes calls.first[:prompt], "Say in one plain sentence that the video is attached"
    end
  end
end
