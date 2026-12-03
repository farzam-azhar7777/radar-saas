require "test_helper"

class MarkAppliedTest < ActionDispatch::IntegrationTest
  test "marking a job applied lands back on the inbox, and a pasted job on Pasted jobs" do
    posting = JobPosting.create!(upwork_id: SecureRandom.hex(6), title: "Rails app", status: "matched", score: 80)
    post mark_applied_job_posting_path(posting), params: { rate_proposed: "$30/hr" }
    assert_redirected_to root_path
    assert_equal [ "applied", "$30/hr" ], [ posting.reload.status, posting.rate_proposed ]
    assert_match "It's under Applied.", flash[:notice]

    pasted = JobPosting.create!(upwork_id: "#{JobPosting::PASTED_ID_PREFIX}#{SecureRandom.hex(4)}", source: "pasted", title: "Pasted job", status: "matched")
    post mark_applied_job_posting_path(pasted)
    assert_redirected_to pasted_jobs_path
  end
end
