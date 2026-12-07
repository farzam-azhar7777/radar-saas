class AddReadyBannerState < ActiveRecord::Migration[8.1]
  def up
    add_column :proposals, :seen_at, :datetime
    add_column :job_postings, :ready_banner_closed_at, :datetime
    # Banners lived in each browser until now. Start clean rather than raise a
    # day of proposals at once.
    execute "UPDATE proposals SET seen_at = CURRENT_TIMESTAMP"
  end

  def down
    remove_column :proposals, :seen_at
    remove_column :job_postings, :ready_banner_closed_at
  end
end
