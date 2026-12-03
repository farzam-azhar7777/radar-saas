require "test_helper"

class ScrollPagingTest < ActionDispatch::IntegrationTest
  setup { JobPosting.delete_all }

  def jobs(count, **attrs)
    count.times { |i| JobPosting.create!({ upwork_id: SecureRandom.hex(6), title: "Rails job #{i}", score: 80, published_at: i.hours.ago }.merge(attrs)) }
  end

  test "the inbox shows the first 50 jobs, counts all of them, and loads the rest as you scroll" do
    jobs(55, status: "matched")
    get root_path(sort: "newest")
    assert_select "[data-keynav-target=item]", 50
    assert_match "55 jobs", response.body
    assert_select "turbo-frame#inbox-page-2[loading=lazy][src*='page=2'][src*='sort=newest']"

    get root_path(sort: "newest", page: 2), headers: { "Turbo-Frame" => "inbox-page-2" }
    assert_select "turbo-frame#inbox-page-2 [data-keynav-target=item]", 5
    assert_select "turbo-frame#inbox-page-3", 0
    assert_no_match "worth a look", response.body
  end

  test "passed over has no 200 cap any more, it pages the same way" do
    jobs(60, status: "ignored", score: 40)
    get filtered_path
    assert_select "[id^=passed_over_job_posting_]", 50
    get filtered_path(page: 2), headers: { "Turbo-Frame" => "passed-over-page-2" }
    assert_select "turbo-frame#passed-over-page-2 [id^=passed_over_job_posting_]", 10
  end

  test "a short list has no next page" do
    jobs(3, status: "matched")
    get root_path
    assert_select "turbo-frame[loading=lazy]", 0
  end
end
