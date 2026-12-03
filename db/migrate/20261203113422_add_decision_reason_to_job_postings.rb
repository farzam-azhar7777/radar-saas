class AddDecisionReasonToJobPostings < ActiveRecord::Migration[8.1]
  def change
    add_column :job_postings, :decision_reason, :json
  end
end
