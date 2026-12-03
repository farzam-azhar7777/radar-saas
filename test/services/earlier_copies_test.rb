require "test_helper"

class EarlierCopiesTest < ActiveSupport::TestCase
  setup do
    @search = SavedSearch.create!(name: "Any", terms: [ "engineer" ], threshold: 0, hot_threshold: 0)
  end

  def row(id, title: "Web3/Blockchain Engineer", country: "Philippines", posted: 1, spent: 0, **extra)
    { "upwork_id" => id, "title" => title, "description" => "Build a dapp.", "client_country" => country,
      "client_total_posted_jobs" => posted, "client_total_spent" => spent, "published_at" => Time.current.iso8601 }.merge(extra)
  end

  def ingest(*rows) = IngestPostings.call(rows, searches: [ @search ])

  def job(id) = JobPosting.find_by!(upwork_id: id)

  test "a reposted job stays in the inbox with a warning, and only its newest copy stays there" do
    ingest(row("a", posted: 1))
    ingest(row("b", title: "Web3/ Blockchain Engineer", posted: 2))

    assert_equal [ 1, job("a").id, "matched" ], [ job("b").repost_count, job("b").repost_of_id, job("b").status ]
    assert_equal "Posted 2 times", job("b").repost_label
    assert_equal "ignored", job("a").status, "the older copy makes way for the newer one"
    assert_equal "superseded", PassReason.for(job("a")).kind

    ingest(row("c", title: "Web3/block chain engineer", posted: 3))

    assert_equal [ 2, job("a").id, "matched" ], [ job("c").repost_count, job("c").repost_of_id, job("c").status ]
    assert job("c").reposted_too_often?
    assert_equal %w[ignored ignored], [ job("a").status, job("b").status ]
    assert_equal "A newer copy of this job is in your inbox.", PassReason.for(job("b")).headline
  end

  test "a copy already written or being written stays where it is" do
    ingest(row("a"))
    job("a").proposals.create!(version: 1, body: "x", generated_at: Time.current)
    ingest(row("b", posted: 2))
    job("b").update!(generation_queued_at: Time.current)
    ingest(row("c", posted: 3))

    assert_equal %w[matched matched matched], %w[a b c].map { |id| job(id).status }
  end

  test "a reposted job below its search's line is still passed over for its score" do
    @search.update!(threshold: 100, hot_threshold: 100)
    ingest(row("a"))
    ingest(row("b", posted: 2))
    ingest(row("c", posted: 3))
    assert_equal "score", PassReason.for(job("c")).kind
  end

  test "the restore task brings back the newest passed-over copy that cleared its line" do
    ingest(row("a"))
    ingest(row("b", posted: 2))
    ingest(row("c", posted: 3))
    JobPosting.update_all(status: "ignored")
    %w[b c].each { |id| job(id).update!(score_reasons: job(id).score_reasons + [ job(id).repost_reason ]) }

    Rails.application.load_tasks unless Rake::Task.task_defined?("radar:restore_reposts")
    assert_output(/Back in the inbox: 1 reposted jobs\./) { Rake::Task["radar:restore_reposts"].execute }
    assert_equal %w[ignored ignored matched], %w[a b c].map { |id| job(id).status }
  end

  test "a country code and its name are the same client" do
    ingest(row("a", country: "ITA"))
    ingest(row("b", country: "Italy", posted: 2))
    assert_equal 1, job("b").repost_count
  end

  test "different clients, different jobs and stale postings are not reposts" do
    ingest(row("a", posted: 5, spent: 900))
    ingest(row("other-country", country: "Kenya", posted: 6, spent: 900))
    ingest(row("fewer-posts", posted: 4, spent: 900))
    ingest(row("less-spent", posted: 6, spent: 100))
    ingest(row("busy-client", posted: 90, spent: 900))
    ingest(row("other-role", title: "Product Owner (Mid Level)", posted: 6, spent: 900))

    assert_equal [ 0 ], JobPosting.where.not(upwork_id: "a").distinct.pluck(:repost_count)
  end

  test "a job from more than 30 days back does not count" do
    ingest(row("a"))
    job("a").update_column(:created_at, 31.days.ago)
    ingest(row("b", posted: 2))
    assert_not job("b").reposted?
  end

  test "the backfill flags jobs already seen and keeps only the newest copy in the inbox" do
    ingest(row("a"))
    ingest(row("b", posted: 2))
    ingest(row("c", posted: 3))
    JobPosting.update_all(repost_of_id: nil, repost_count: 0, status: "matched")

    Rails.application.load_tasks unless Rake::Task.task_defined?("radar:flag_reposts")
    assert_output(/Flagged 2 reposts\. Moved 2 older copies out of the inbox\./) { Rake::Task["radar:flag_reposts"].execute }

    assert_equal [ 0, 1, 2 ], %w[a b c].map { |id| job(id).repost_count }
  end
end
