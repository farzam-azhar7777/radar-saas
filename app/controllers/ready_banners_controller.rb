# The "Proposal ready" banner, kept on the server so every browser agrees.
class ReadyBannersController < ApplicationController
  before_action { @posting = JobPosting.find(params[:job_posting_id]) }

  # Looked at on the job's own page.
  def update
    @posting.proposals_seen!
    head :no_content
  end

  # Closed with the X: never again for this job.
  def destroy
    @posting.close_ready_banner!
    head :no_content
  end
end
