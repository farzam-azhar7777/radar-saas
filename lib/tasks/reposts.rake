namespace :radar do
  desc "Flag jobs already seen that repeat an earlier job, and keep only the newest unwritten copy of each in the inbox"
  task flag_reposts: :environment do
    flagged = 0
    JobPosting.order(:created_at, :id).each do |posting|
      EarlierCopies.flag!(posting)
      next unless posting.repost_of_id_changed? || posting.repost_count_changed?

      posting.update_columns(repost_of_id: posting.repost_of_id, repost_count: posting.repost_count)
      flagged += 1
    end
    before = JobPosting.where(status: "matched").count
    JobPosting.where(repost_count: 1..).order(:created_at).each { |p| EarlierCopies.pass_over_older(p) }
    puts "Flagged #{flagged} reposts. Moved #{before - JobPosting.where(status: 'matched').count} older copies out of the inbox."
  end

  desc "Bring reposted jobs that cleared their search back to the inbox, newest copy only"
  task restore_reposts: :environment do
    passed = JobPosting.includes(:saved_search).where(status: "ignored").where.missing(:proposals)
                       .select { |p| PassReason.for(p).kind == "reposted" }
    newest = passed.reject { |p| JobPosting.where(repost_of_id: p.repost_of_id || p.id).where(created_at: p.created_at..).where.not(id: p.id).exists? }
    restored = newest.select { |p| p.saved_search && p.score.to_i >= p.saved_search.threshold }
    restored.each { |p| p.update!(status: "matched", score_reasons: Array(p.score_reasons).reject { |r| r["key"] == "reposted" }) }
    puts "Back in the inbox: #{restored.size} reposted jobs."
  end
end
