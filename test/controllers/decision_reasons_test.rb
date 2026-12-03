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
    suggestion = advice.find { |s| s.key == "limit:hourly_rate:min:45" }
    assert_equal "Skip jobs where the hourly rate is under $45/hr?", suggestion.question

    post apply_reason_advice_path, params: { key: suggestion.key }
    assert_equal 45, JobLimits.current.bound("hourly_rate", "min")
    assert_empty advice
  end

  test "the reasons show the job's own client facts, and only the ones that apply" do
    posting = job(client_country: "IND", client_rating: 4.2, client_total_posted_jobs: 4, client_jobs_with_hires: 1,
                  client_total_spent: 300, client_payment_verified: false, total_applicants: 23, experience_level: "ENTRY_LEVEL")
    kinds = DecisionReason.not_interested_for(posting)
    assert_equal [ "Client in India", "Client rated 4.2★", "Hire rate 25%", "Client spent $300", "Only 4 jobs posted",
                   "Payment not verified", "23 bids already", "Entry level", "Pays too little, $40/hr" ],
                 kinds.values_at(*%w[client_location client_rating hire_rate low_spend new_client unverified too_many_bids too_junior low_pay])

    plain = DecisionReason.not_interested_for(job(client_rating: 5, total_applicants: 2))
    assert_equal %w[wrong_tech not_my_work vague low_pay other], plain.keys
  end

  test "each client reason suggests the matching limit" do
    { { client_rating: 4.2 } => [ "client_rating", "limit:client_rating:min:4.3" ],
      { client_total_posted_jobs: 10, client_jobs_with_hires: 2 } => [ "hire_rate", "limit:hire_rate:min:25" ],
      { client_total_spent: 300 } => [ "low_spend", "limit:client_spent:min:500" ],
      { client_total_posted_jobs: 2 } => [ "new_client", "limit:client_jobs_posted:min:3" ],
      { total_applicants: 23 } => [ "too_many_bids", "limit:bids:max:20" ] }.each do |facts, (kind, key)|
      JobPosting.update_all(decision_reason: nil)
      dismiss(job(**facts), kind)
      assert_equal [ key ], advice.map(&:key), kind
    end
    assert_equal "Skip jobs where the bids so far is over 20?", advice.first.question
  end

  test "client location suggests skipping that country in every search, and the score then skips it" do
    other_search = SavedSearch.create!(name: "Node", terms: [ "node" ], threshold: 70, hot_threshold: 80)
    job(status: "applied", client_country: "India")
    dismiss(job(client_country: "IND"), "client_location")
    suggestion = advice.find { |s| s.key == "country:India" }
    assert_equal "Skip clients in India?", suggestion.question
    assert_match "1 job you applied to came from there", suggestion.detail

    post apply_reason_advice_path, params: { key: suggestion.key }
    assert_equal [ [ "India" ], [ "India" ] ], [ @rails.reload.excluded_countries, other_search.reload.excluded_countries ]
    assert_equal 0, ScoreJobPosting.call(job(client_country: "IND")).score
    assert_empty advice

    get edit_saved_search_path(@rails)
    assert_select "input[name='saved_search[excluded_countries_text]'][value=India]"
    patch saved_search_path(@rails), params: { saved_search: { excluded_countries_text: "" } }
    assert_empty @rails.reload.excluded_countries
  end

  test "Other keeps the note in your own words, and the job page shows it" do
    posting = job
    get root_path
    assert_select "input[name='reason[kind]'][value=other][data-required=true]"

    dismiss(posting, "other", "Client wanted free work as a test")
    get job_posting_path(posting)
    assert_match "Not interested: Other: Client wanted free work as a test", response.body
  end

  test "moving a job back offers to undo the exact rule that passed it over" do
    @rails.update!(excluded_keywords: [ "wordpress" ], excluded_countries: [ "India" ])
    by_word = job(status: "ignored", score: 0)
    assert_equal "“wordpress” is fine for me", DecisionReason.move_back_for(by_word)["word_ok"]
    assert_nil DecisionReason.move_back_for(by_word)["line_too_strict"]

    post promote_job_posting_path(by_word), params: { reason: { kind: "word_ok" } }
    suggestion = advice.find { |s| s.key == "unexclude:#{@rails.id}:wordpress" }
    post apply_reason_advice_path, params: { key: suggestion.key }
    assert_empty @rails.reload.excluded_keywords

    by_country = job(status: "ignored", score: 0, description: "Rails", client_country: "IND")
    post promote_job_posting_path(by_country), params: { reason: { kind: "location_ok" } }
    assert_equal "Stop skipping clients in India?", advice.first.question
    post apply_reason_advice_path, params: { key: advice.first.key }
    assert_empty @rails.reload.excluded_countries
  end

  test "a limit that passed a job over can be loosened to let jobs like it through" do
    JobLimits.new("hourly_rate" => { "min" => 50 }).save
    passed = job(status: "ignored", hourly_min: 35, hourly_max: 40)
    assert_equal "Hourly rate $40/hr is fine", DecisionReason.move_back_for(passed)["limit_ok"]

    post promote_job_posting_path(passed), params: { reason: { kind: "limit_ok" } }
    assert_equal "Lower your minimum hourly rate to $40/hr?", advice.first.question
    post apply_reason_advice_path, params: { key: advice.first.key }
    assert_equal 40, JobLimits.current.bound("hourly_rate", "min")
    assert_empty advice
  end

  test "Not now hides a suggestion for good, and Other is only remembered" do
    dismiss(job, "other", "Client wanted free work")
    assert_empty advice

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
