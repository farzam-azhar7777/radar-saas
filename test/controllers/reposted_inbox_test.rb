require "test_helper"

class RepostedInboxTest < ActionDispatch::IntegrationTest
  test "a job posted too often shows its warning on the inbox row" do
    first = JobPosting.create!(upwork_id: SecureRandom.hex(6), title: "Full Stack Developer", status: "ignored", score: 90)
    JobPosting.create!(upwork_id: SecureRandom.hex(6), title: "Full Stack Developer", status: "matched", score: 93,
                       repost_of: first, repost_count: 4)
    get root_path
    assert_select ".text-warn", text: /Posted 5 times.*often not really hiring/
  end
end
