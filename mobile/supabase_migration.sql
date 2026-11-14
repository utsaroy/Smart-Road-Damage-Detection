-- ============================================================
-- Supabase PostgreSQL Schema Update for Damage Reports
-- Supports Community Verification & Repair Resolution Voting
-- ============================================================

-- 1. Add verification and resolution voting columns to damage_reports
ALTER TABLE damage_reports 
ADD COLUMN IF NOT EXISTS verification_count INTEGER NOT NULL DEFAULT 1;

ALTER TABLE damage_reports 
ADD COLUMN IF NOT EXISTS upvoted_user_ids JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE damage_reports 
ADD COLUMN IF NOT EXISTS resolve_votes_count INTEGER NOT NULL DEFAULT 0;

ALTER TABLE damage_reports 
ADD COLUMN IF NOT EXISTS resolve_voted_user_ids JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE damage_reports 
ADD COLUMN IF NOT EXISTS last_verified_at TIMESTAMPTZ DEFAULT NOW();

ALTER TABLE damage_reports 
ADD COLUMN IF NOT EXISTS parent_report_id TEXT REFERENCES damage_reports(id) ON DELETE SET NULL;

-- 2. Performance indexes (for filtering pending resolution & spatial/deduplication queries)
CREATE INDEX IF NOT EXISTS idx_damage_reports_status ON damage_reports(status);
CREATE INDEX IF NOT EXISTS idx_damage_reports_parent_id ON damage_reports(parent_report_id);
CREATE INDEX IF NOT EXISTS idx_damage_reports_verification ON damage_reports(verification_count DESC);
CREATE INDEX IF NOT EXISTS idx_damage_reports_resolve_votes ON damage_reports(resolve_votes_count DESC);

-- 3. Column Documentation for Authority Web Dashboard
COMMENT ON COLUMN damage_reports.verification_count IS 'Number of community citizen confirmations for this hazard defect';
COMMENT ON COLUMN damage_reports.upvoted_user_ids IS 'JSON array of user IDs or display names who verified this defect';
COMMENT ON COLUMN damage_reports.resolve_votes_count IS 'Number of citizens who voted that this defect has been repaired/fixed';
COMMENT ON COLUMN damage_reports.resolve_voted_user_ids IS 'JSON array of user IDs or display names who voted it repaired';
COMMENT ON COLUMN damage_reports.parent_report_id IS 'Parent report ID if this capture was submitted as a verification of an existing pin';

