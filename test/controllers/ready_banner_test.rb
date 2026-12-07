require "test_helper"

# The "Proposal ready" banner is kept on the server, so closing it in one
# browser closes it everywhere, and a job that is done never raises it again.
class ReadyBannerTest < ActionDispatch::IntegrationTest
  setup do
    @posting = JobPosting.create!(upwork_id: "rb-#{SecureRandom.hex(4)}", title: "Stripe Connect marketplace",
                                  status: "matched", score: 85, published_at: 1.hour.ago)
  end

  def write(version) = @posting.proposals.create!(version: version, body: "Letter.", generated_at: Time.current, checks: { "passed" => true })

  def banners
    get alerts_path, as: :json
    response.parsed_body["written"].map { |w| w["id"] }
  end

  test "a new proposal raises the banner, with where to close it" do
    proposal = write(1)
    get alerts_path, as: :json

    item = response.parsed_body["written"].sole
    assert_equal proposal.id, item["id"]
    assert_equal job_posting_ready_banner_path(@posting), item["banner_url"]
  end

  test "closed with the X, the job never raises it again, not even for a new version" do
    write(1)
    delete job_posting_ready_banner_path(@posting)
    assert_response :no_content

    assert_empty banners
    write(2)
    assert_empty banners
  end

  test "marking the job applied or not interested ends the banner" do
    write(1)
    post mark_applied_job_posting_path(@posting)
    assert_empty banners

    other = JobPosting.create!(upwork_id: "rb2-#{SecureRandom.hex(4)}", title: "Other", status: "matched", score: 80)
    other.proposals.create!(version: 1, body: "Letter.", generated_at: Time.current, checks: { "passed" => true })
    other.update!(status: "dismissed")
    assert_empty banners
  end

  test "opening the job sees what is written, a later version still raises it" do
    write(1)
    get job_posting_path(@posting)
    assert_empty banners

    later = write(2)
    assert_equal [ later.id ], banners

    patch job_posting_ready_banner_path(@posting)
    assert_empty banners
  end
end
