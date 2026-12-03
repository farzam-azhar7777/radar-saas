require "test_helper"

class DecisionReasonsTest < ActionDispatch::IntegrationTest
  setup do
    @rails = SavedSearch.create!(name: "Rails", terms: [ "rails developer" ], threshold: 70, hot_threshold: 80, excluded_keywords: [])
  end

  def job(**over)
    JobPosting.create!({ upwork_id: SecureRandom.hex(6), title: "Rails app", description: "Rails and WordPress site", status: "matched",
                         score: 80, saved_search: @rails, hourly_max: 40 }.merge(over))
  end

  def dismiss(posting, kind = nil, detail = nil, **extra)
    post dismiss_job_posting_path(posting), params: { reason: { kind: kind, detail: detail }, from: "list" }.merge(extra)
  end

  def advice = ReasonAdvice.suggestions

  test "not interested keeps the reason, skip keeps none, and the inbox row offers the reasons" do
    posting = job
    get root_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(posting, :dismiss)}-wrong_tech[type=radio]"

    dismiss(posting, "wrong_tech", "  WordPress ")
    assert_equal [ "dismissed", "wrong_tech", "wordpress" ], [ posting.reload.status, posting.decision_reason["kind"], posting.decision_reason["word"] ]

    other = job
    dismiss(other, "wrong_tech", "WordPress", skip: "1")
    assert_equal [ "dismissed", nil ], [ other.reload.status, other.decision_reason ]
  end

  test "a wrong-tech reason suggests skipping the word in that search, and applying it adds the exclusion" do
    dismiss(job, "wrong_tech", "WordPress")
    suggestion = advice.find { |s| s.key == "exclude:#{@rails.id}:wordpress" }
    assert_equal "Skip jobs that mention “wordpress” in the Rails search?", suggestion.question

    get root_path
    assert_select "button", text: "Yes, do that"

    post apply_reason_advice_path, params: { key: suggestion.key }
    assert_includes @rails.reload.excluded_keywords, "wordpress"
    assert_empty advice, "an applied rule is not suggested again"
  end

  test "a word that is part of the search's own terms is never suggested as an exclusion, and jobs you applied to are a warning" do
    dismiss(job, "not_my_work", "rails")
    assert_empty advice

    job(status: "applied", description: "Shopify store plus Rails")
    dismiss(job, "wrong_tech", "shopify")
    assert_match "1 job you applied to mention it too", advice.first.detail
  end

  test "moving a passed-over job back for a word suggests adding it to the search" do
    passed = job(status: "ignored", score: 50, title: "Payments processing", description: "Payment gateway work")
    get filtered_path
    assert_select "##{ActionView::RecordIdentifier.dom_id(passed, :promote)}-my_work[type=radio]"

    post promote_job_posting_path(passed), params: { reason: { kind: "my_work", detail: "payments" } }
    assert_equal "my_work", passed.reload.decision_reason["kind"]

    suggestion = advice.find { |s| s.key == "term:#{@rails.id}:payments" }
    assert_equal "Add “payments” to the Rails search?", suggestion.question
    post apply_reason_advice_path, params: { key: suggestion.key }
    assert_includes @rails.reload.terms, "payments"
  end

  test "pays too little suggests a minimum just above the job's top rate, unless a stricter one is set" do
    dismiss(job(hourly_max: 40), "low_pay")
    suggestion = advice.find { |s| s.key == "limit:hourly_rate:45" }
    assert_equal "Skip jobs where the hourly rate is under $45/hr?", suggestion.question

    post apply_reason_advice_path, params: { key: suggestion.key }
    assert_equal 45, JobLimits.current.bound("hourly_rate", "min")
    assert_empty advice
  end

  test "a risky client suggests a limit on its weakest stat" do
    dismiss(job(client_total_posted_jobs: 10, client_jobs_with_hires: 2), "risky_client")
    assert_equal "limit:hire_rate:25", advice.first.key
  end

  test "Not now hides a suggestion for good, and Other is only remembered" do
    dismiss(job, "other", "Client wanted free work")
    assert_empty advice
    assert_equal "Other: Client wanted free work", DecisionReason.label(JobPosting.last.decision_reason)

    dismiss(job, "wrong_tech", "wordpress")
    delete dismiss_reason_advice_path, params: { key: advice.first.key }
    assert_empty advice
  end

  test "the job page says why it was passed on" do
    posting = job
    dismiss(posting, "wrong_tech", "wordpress")
    get job_posting_path(posting)
    assert_match "Not interested: Wrong tech: wordpress", response.body
  end
end
