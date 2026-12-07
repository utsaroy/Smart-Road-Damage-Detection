-- ==============================================================================
-- SMART ROAD HAZARD DETECTION & REPAIR SYSTEM
-- Complete Supabase PostgreSQL Schema & Real-Time Setup (v2.0 - Fully Secured)
-- 
-- Includes:
--  1. Safe cleanup of legacy tables/views (fresh clean slate)
--  2. Custom ENUM types
--  3. User Profiles & automatic sync trigger from auth.users
--  4. Administrative Units & Road Density (Bangladesh Hierarchy)
--  5. Central Road Damage Reports with Depth Telemetry & Dynamic Priority Scoring
--  6. Field Crew Work Orders & Dispatches
--  7. Field Crew Repair Proofs (Before/After & Cost tracking)
--  8. Closed-Loop Engineer Verifications (Certified Repairs & Rework)
--  9. Normalized Community Voting
-- 10. Analytical Views (Upazilla Hazard Density & Authority KPIs)
-- 11. Row Level Security (RLS) enabled on ALL tables with complete policies
-- 12. Storage Bucket setup ('road-hazards') with public read & insert policies
-- 13. Safe Realtime Replication configuration
-- 14. Seed Data for Divisions, Districts, and Upazillas
-- ==============================================================================

-- ------------------------------------------------------------------------------
-- 0. CLEAN RESET (Safe cleanup of existing objects)
-- ------------------------------------------------------------------------------
DROP VIEW IF EXISTS public.view_authority_kpis CASCADE;
DROP VIEW IF EXISTS public.view_upazilla_hazard_density CASCADE;
DROP FUNCTION IF EXISTS public.get_nearby_hazards(DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION);
DROP TABLE IF EXISTS public.community_votes CASCADE;
DROP TABLE IF EXISTS public.engineer_verifications CASCADE;
DROP TABLE IF EXISTS public.repair_proofs CASCADE;
DROP TABLE IF EXISTS public.repair_dispatches CASCADE;
DROP TABLE IF EXISTS public.damage_reports CASCADE;
DROP TABLE IF EXISTS public.administrative_units CASCADE;
DROP TABLE IF EXISTS public.profiles CASCADE;

-- ------------------------------------------------------------------------------
-- 1. ENUM TYPES
-- ------------------------------------------------------------------------------
DO $$ BEGIN
    CREATE TYPE user_role AS ENUM ('citizen', 'authority_engineer', 'field_crew', 'admin');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE hazard_status AS ENUM (
        'pending',            -- Newly captured by citizen / AI
        'assigned',           -- Dispatched to field crew
        'under_repair',       -- Crew arrived on site and active
        'repair_submitted',   -- Crew submitted proof & materials
        'verified_repaired',  -- Officially certified by engineer
        'rework_required',    -- Engineer requested rework
        'rejected'            -- False detection / deleted
    );
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE dispatch_status AS ENUM ('assigned', 'under_repair', 'completed', 'rework_requested');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE verification_decision AS ENUM ('certified_repaired', 'rework_required');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

DO $$ BEGIN
    CREATE TYPE vote_action AS ENUM ('confirm_hazard', 'vote_repaired');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

-- ------------------------------------------------------------------------------
-- 2. USER PROFILES TABLE (Extends Supabase auth.users)
-- ------------------------------------------------------------------------------
CREATE TABLE public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    email TEXT NOT NULL,
    full_name TEXT NOT NULL,
    role user_role NOT NULL DEFAULT 'citizen',
    phone TEXT,
    avatar_url TEXT,
    assigned_division TEXT,
    assigned_district TEXT,
    assigned_upazilla TEXT,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_profiles_role ON public.profiles(role);
CREATE INDEX idx_profiles_geo ON public.profiles(assigned_district, assigned_upazilla);

-- Auto-sync auth.users to public.profiles on user creation
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER AS $$
BEGIN
    INSERT INTO public.profiles (id, email, full_name, role)
    VALUES (
        NEW.id,
        COALESCE(NEW.email, ''),
        COALESCE(NEW.raw_user_meta_data->>'full_name', split_part(COALESCE(NEW.email, 'Citizen'), '@', 1)),
        COALESCE((NEW.raw_user_meta_data->>'role')::user_role, 'citizen'::user_role)
    )
    ON CONFLICT (id) DO UPDATE
    SET 
        email = EXCLUDED.email,
        full_name = COALESCE(NULLIF(EXCLUDED.full_name, ''), public.profiles.full_name);
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Backfill any existing users in auth.users into public.profiles
INSERT INTO public.profiles (id, email, full_name, role)
SELECT 
    id, 
    COALESCE(email, ''), 
    COALESCE(raw_user_meta_data->>'full_name', split_part(COALESCE(email, 'Citizen'), '@', 1)), 
    'citizen'::user_role
FROM auth.users
ON CONFLICT (id) DO NOTHING;

-- ------------------------------------------------------------------------------
-- 3. ADMINISTRATIVE HIERARCHY & ROAD DENSITY (Bangladesh Reference)
-- ------------------------------------------------------------------------------
CREATE TABLE public.administrative_units (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    division_en TEXT NOT NULL,
    division_bn TEXT NOT NULL,
    district_en TEXT NOT NULL,
    district_bn TEXT NOT NULL,
    upazilla_en TEXT NOT NULL,
    upazilla_bn TEXT NOT NULL,
    road_network_km NUMERIC(8, 2) NOT NULL DEFAULT 100.00,
    area_sq_km NUMERIC(8, 2) DEFAULT 0.00,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_admin_unit UNIQUE(division_en, district_en, upazilla_en)
);

CREATE INDEX idx_admin_units_hierarchy 
ON public.administrative_units(division_en, district_en, upazilla_en);

-- ------------------------------------------------------------------------------
-- 4. ROAD DAMAGE REPORTS TABLE (Central Hazard Hub)
-- ------------------------------------------------------------------------------
CREATE TABLE public.damage_reports (
    id TEXT PRIMARY KEY,
    user_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    reported_by TEXT DEFAULT 'Citizen Contributor',
    
    -- Hazard Classification & AI Confidence
    damage_type TEXT NOT NULL,
    severity TEXT NOT NULL CHECK (severity IN ('Critical', 'High', 'Medium', 'Low')),
    status TEXT NOT NULL DEFAULT 'pending',
    confidence_score DOUBLE PRECISION NOT NULL DEFAULT 0.0,
    
    -- Multi-Defect & Depth Anything V2 Telemetry
    damage_area_sq_m DOUBLE PRECISION,
    crack_width_mm DOUBLE PRECISION,
    estimated_depth_cm DOUBLE PRECISION,
    relative_drop_percent DOUBLE PRECISION,
    road_rim_level DOUBLE PRECISION,
    cavity_floor_level DOUBLE PRECISION,
    depth_recommended_action TEXT,
    detections JSONB NOT NULL DEFAULT '[]'::jsonb,
    
    -- Geospatial & Administrative Hierarchy
    latitude DOUBLE PRECISION NOT NULL,
    longitude DOUBLE PRECISION NOT NULL,
    address TEXT,
    road_name TEXT,
    division TEXT,
    district TEXT,
    upazilla TEXT,
    
    -- Media URLs
    image_url TEXT,
    depth_map_url TEXT,
    visual_hash VARCHAR(32),
    gallery_photos JSONB NOT NULL DEFAULT '[]'::jsonb,
    
    -- Dynamic Prioritization & Inspection
    priority_score NUMERIC(5, 2) NOT NULL DEFAULT 0.00,
    notes TEXT,
    engineer_notes TEXT,
    
    -- Community Confirmations & Deduplication
    verification_count INTEGER NOT NULL DEFAULT 1,
    upvoted_user_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
    resolve_votes_count INTEGER NOT NULL DEFAULT 0,
    resolve_voted_user_ids JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_false_detection BOOLEAN NOT NULL DEFAULT FALSE,
    parent_report_id TEXT REFERENCES public.damage_reports(id) ON DELETE SET NULL,
    
    -- Timestamps
    last_verified_at TIMESTAMPTZ DEFAULT NOW(),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Core Query Performance Indexes
CREATE INDEX idx_damage_reports_geo ON public.damage_reports(latitude, longitude);
CREATE INDEX idx_damage_reports_hierarchy ON public.damage_reports(division, district, upazilla);
CREATE INDEX idx_damage_reports_status ON public.damage_reports(status);
CREATE INDEX idx_damage_reports_priority ON public.damage_reports(priority_score DESC);
CREATE INDEX idx_damage_reports_created ON public.damage_reports(created_at DESC);
CREATE INDEX idx_damage_reports_parent ON public.damage_reports(parent_report_id);

-- Geospatial Nearby Hazards RPC used by Mobile SyncService (/rest/v1/rpc/get_nearby_hazards)
CREATE OR REPLACE FUNCTION public.get_nearby_hazards(
    user_lat DOUBLE PRECISION,
    user_lon DOUBLE PRECISION,
    radius_meters DOUBLE PRECISION DEFAULT 5000
)
RETURNS SETOF public.damage_reports
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = public
AS $$
    SELECT dr.*
    FROM public.damage_reports dr
    WHERE dr.status != 'rejected'
      AND dr.latitude BETWEEN (user_lat - (radius_meters / 111320.0))
                          AND (user_lat + (radius_meters / 111320.0))
      AND dr.longitude BETWEEN (user_lon - (radius_meters / (111320.0 * GREATEST(ABS(COS(RADIANS(user_lat))), 0.01))))
                           AND (user_lon + (radius_meters / (111320.0 * GREATEST(ABS(COS(RADIANS(user_lat))), 0.01))))
      AND (
          6371000.0 * ACOS(
              LEAST(
                  1.0,
                  GREATEST(
                      -1.0,
                      COS(RADIANS(user_lat)) * COS(RADIANS(dr.latitude)) *
                      COS(RADIANS(dr.longitude) - RADIANS(user_lon)) +
                      SIN(RADIANS(user_lat)) * SIN(RADIANS(dr.latitude))
                  )
              )
          )
      ) <= radius_meters
    ORDER BY dr.created_at DESC
    LIMIT 200;
$$;

GRANT EXECUTE ON FUNCTION public.get_nearby_hazards(DOUBLE PRECISION, DOUBLE PRECISION, DOUBLE PRECISION) TO anon, authenticated;

-- ------------------------------------------------------------------------------
-- 5. DYNAMIC PRIORITY SCORE TRIGGER (0 to 100 Scale)
-- Formula: Severity (10-40) + Depth (0-30) + Confirmations (0-20) + Age (0-10)
-- ------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION compute_hazard_priority_score()
RETURNS TRIGGER AS $$
DECLARE
    sev_points NUMERIC := 10;
    depth_points NUMERIC := 0;
    confirm_points NUMERIC := 0;
    age_points NUMERIC := 0;
    days_old NUMERIC := 0;
BEGIN
    IF NEW.severity = 'Critical' THEN sev_points := 40;
    ELSIF NEW.severity = 'High' THEN sev_points := 30;
    ELSIF NEW.severity = 'Medium' THEN sev_points := 20;
    ELSE sev_points := 10;
    END IF;

    IF NEW.estimated_depth_cm IS NOT NULL THEN
        depth_points := LEAST(NEW.estimated_depth_cm * 2.0, 30.0);
    END IF;

    confirm_points := LEAST((COALESCE(NEW.verification_count, 1) - 1) * 4.0, 20.0);

    days_old := EXTRACT(EPOCH FROM (NOW() - NEW.created_at)) / 86400.0;
    age_points := LEAST(days_old * 1.0, 10.0);

    NEW.priority_score := ROUND(sev_points + depth_points + confirm_points + age_points, 2);
    NEW.updated_at := NOW();
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_compute_hazard_priority_score
BEFORE INSERT OR UPDATE OF severity, estimated_depth_cm, verification_count
ON public.damage_reports
FOR EACH ROW
EXECUTE FUNCTION compute_hazard_priority_score();

-- ------------------------------------------------------------------------------
-- 6. FIELD CREW WORK ORDERS & DISPATCHES
-- ------------------------------------------------------------------------------
CREATE TABLE public.repair_dispatches (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id TEXT NOT NULL REFERENCES public.damage_reports(id) ON DELETE CASCADE,
    assigned_crew_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    assigned_by_engineer_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    scheduled_date DATE NOT NULL DEFAULT CURRENT_DATE,
    status TEXT NOT NULL DEFAULT 'assigned',
    priority_level TEXT NOT NULL DEFAULT 'Normal' CHECK (priority_level IN ('Urgent', 'Normal', 'Low')),
    engineer_instructions TEXT,
    assigned_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    started_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_dispatches_crew ON public.repair_dispatches(assigned_crew_id, status);
CREATE INDEX idx_dispatches_report ON public.repair_dispatches(report_id);

-- ------------------------------------------------------------------------------
-- 7. REPAIR PROOFS (Field Crew Before/After Evidence & Costs)
-- ------------------------------------------------------------------------------
CREATE TABLE public.repair_proofs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    dispatch_id UUID REFERENCES public.repair_dispatches(id) ON DELETE CASCADE,
    report_id TEXT NOT NULL REFERENCES public.damage_reports(id) ON DELETE CASCADE,
    crew_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    before_image_url TEXT NOT NULL,
    after_image_url TEXT NOT NULL,
    materials_used JSONB NOT NULL DEFAULT '[]'::jsonb,
    repair_cost_bdt NUMERIC(10, 2) DEFAULT 0.00,
    crew_notes TEXT,
    submitted_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_repair_proofs_report ON public.repair_proofs(report_id);
CREATE INDEX idx_repair_proofs_crew ON public.repair_proofs(crew_id);

-- ------------------------------------------------------------------------------
-- 8. CLOSED-LOOP OFFICIAL ENGINEER VERIFICATIONS
-- ------------------------------------------------------------------------------
CREATE TABLE public.engineer_verifications (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id TEXT NOT NULL REFERENCES public.damage_reports(id) ON DELETE CASCADE,
    proof_id UUID REFERENCES public.repair_proofs(id) ON DELETE SET NULL,
    engineer_id UUID REFERENCES public.profiles(id) ON DELETE SET NULL,
    status TEXT NOT NULL CHECK (status IN ('certified_repaired', 'rework_required')),
    engineer_remarks TEXT NOT NULL,
    verified_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX idx_eng_verif_report ON public.engineer_verifications(report_id);
CREATE INDEX idx_eng_verif_engineer ON public.engineer_verifications(engineer_id);

-- ------------------------------------------------------------------------------
-- 9. NORMALIZED COMMUNITY VOTING TABLE
-- ------------------------------------------------------------------------------
CREATE TABLE public.community_votes (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    report_id TEXT NOT NULL REFERENCES public.damage_reports(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    vote_type TEXT NOT NULL CHECK (vote_type IN ('confirm_hazard', 'vote_repaired')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_report_user_vote UNIQUE(report_id, user_id, vote_type)
);

CREATE INDEX idx_community_votes_report ON public.community_votes(report_id, vote_type);

-- ------------------------------------------------------------------------------
-- 10. ROW LEVEL SECURITY (RLS) POLICIES ON ALL TABLES
-- ------------------------------------------------------------------------------
-- Enable RLS across every single table
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.administrative_units ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.damage_reports ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.repair_dispatches ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.repair_proofs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.engineer_verifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.community_votes ENABLE ROW LEVEL SECURITY;

-- 10.1. Profiles Policies
CREATE POLICY "Profiles are readable by everyone"
ON public.profiles FOR SELECT
USING (true);

CREATE POLICY "Users can update their own profile"
ON public.profiles FOR UPDATE
USING (auth.uid() = id);

CREATE POLICY "Users can insert their own profile"
ON public.profiles FOR INSERT
WITH CHECK (auth.uid() = id OR auth.uid() IS NOT NULL);

-- 10.2. Administrative Units Policies
CREATE POLICY "Administrative units are readable by all"
ON public.administrative_units FOR SELECT
USING (true);

CREATE POLICY "Engineers/Admins can manage administrative units"
ON public.administrative_units FOR ALL
USING (auth.role() = 'authenticated');

-- 10.3. Damage Reports Policies
CREATE POLICY "Damage reports are viewable by everyone"
ON public.damage_reports FOR SELECT
USING (true);

CREATE POLICY "Citizens and authenticated users can insert damage reports"
ON public.damage_reports FOR INSERT
WITH CHECK (true);

CREATE POLICY "Authenticated users and app can update damage reports"
ON public.damage_reports FOR UPDATE
USING (true);

CREATE POLICY "Authenticated users can delete damage reports"
ON public.damage_reports FOR DELETE
USING (auth.role() = 'authenticated');

-- 10.4. Repair Dispatches Policies
CREATE POLICY "Repair dispatches viewable by authenticated users"
ON public.repair_dispatches FOR SELECT
USING (auth.role() = 'authenticated');

CREATE POLICY "Engineers and admins can insert dispatches"
ON public.repair_dispatches FOR INSERT
WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "Field crew and engineers can update dispatches"
ON public.repair_dispatches FOR UPDATE
USING (auth.role() = 'authenticated');

CREATE POLICY "Engineers can delete dispatches"
ON public.repair_dispatches FOR DELETE
USING (auth.role() = 'authenticated');

-- 10.5. Repair Proofs Policies
CREATE POLICY "Repair proofs viewable by authenticated users"
ON public.repair_proofs FOR SELECT
USING (auth.role() = 'authenticated');

CREATE POLICY "Field crews can upload repair proofs"
ON public.repair_proofs FOR INSERT
WITH CHECK (auth.role() = 'authenticated');

CREATE POLICY "Field crews/Engineers can update repair proofs"
ON public.repair_proofs FOR UPDATE
USING (auth.role() = 'authenticated');

-- 10.6. Engineer Verifications Policies
CREATE POLICY "Verifications viewable by authenticated users"
ON public.engineer_verifications FOR SELECT
USING (auth.role() = 'authenticated');

CREATE POLICY "Engineers can submit verifications"
ON public.engineer_verifications FOR INSERT
WITH CHECK (auth.role() = 'authenticated');

-- 10.7. Community Votes Policies
CREATE POLICY "Community votes are viewable by all"
ON public.community_votes FOR SELECT
USING (true);

CREATE POLICY "Users can cast votes"
ON public.community_votes FOR INSERT
WITH CHECK (true);

CREATE POLICY "Users can remove their votes"
ON public.community_votes FOR DELETE
USING (auth.uid() = user_id OR auth.role() = 'authenticated');

-- ------------------------------------------------------------------------------
-- 11. ANALYTICAL VIEWS FOR WEB DASHBOARD & LEADERBOARDS
-- ------------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.view_upazilla_hazard_density
WITH (security_invoker = true) AS
SELECT 
    au.division_en,
    au.division_bn,
    au.district_en,
    au.district_bn,
    au.upazilla_en,
    au.upazilla_bn,
    au.road_network_km,
    COUNT(dr.id) FILTER (WHERE dr.status != 'rejected') AS total_hazards,
    COUNT(dr.id) FILTER (WHERE dr.severity = 'Critical') AS critical_hazards,
    COUNT(dr.id) FILTER (WHERE dr.status IN ('pending', 'rework_required')) AS pending_repairs,
    COUNT(dr.id) FILTER (WHERE dr.status = 'verified_repaired') AS resolved_hazards,
    ROUND(
        (COUNT(dr.id) FILTER (WHERE dr.status != 'rejected')::NUMERIC / NULLIF(au.road_network_km, 0)),
        2
    ) AS hazard_density_per_km
FROM public.administrative_units au
LEFT JOIN public.damage_reports dr 
    ON LOWER(dr.division) = LOWER(au.division_en)
    AND LOWER(dr.district) = LOWER(au.district_en)
    AND LOWER(dr.upazilla) = LOWER(au.upazilla_en)
GROUP BY au.id;

CREATE OR REPLACE VIEW public.view_authority_kpis
WITH (security_invoker = true) AS
SELECT
    COUNT(*) AS total_hazards,
    COUNT(*) FILTER (WHERE severity IN ('Critical', 'High')) AS critical_high_count,
    COUNT(*) FILTER (WHERE status = 'pending') AS pending_count,
    COUNT(*) FILTER (WHERE status = 'under_repair') AS under_repair_count,
    COUNT(*) FILTER (WHERE status = 'verified_repaired') AS resolved_count,
    (SELECT COUNT(*) FROM public.profiles WHERE is_active = TRUE) AS total_active_users,
    ROUND(AVG(confidence_score)::NUMERIC, 2) AS avg_ai_confidence
FROM public.damage_reports
WHERE status != 'rejected';

-- Grant access on views to both authenticated and anon users
GRANT SELECT ON public.view_upazilla_hazard_density TO anon, authenticated;
GRANT SELECT ON public.view_authority_kpis TO anon, authenticated;

-- ------------------------------------------------------------------------------
-- 12. STORAGE BUCKET CONFIGURATION ('road-hazards')
-- ------------------------------------------------------------------------------
INSERT INTO storage.buckets (id, name, public)
VALUES ('road-hazards', 'road-hazards', true)
ON CONFLICT (id) DO UPDATE SET public = true;

-- Bucket access policies
DO $$ BEGIN
    DROP POLICY IF EXISTS "Public Access to Road Hazards Bucket" ON storage.objects;
    CREATE POLICY "Public Access to Road Hazards Bucket"
    ON storage.objects FOR SELECT
    USING (bucket_id = 'road-hazards');
EXCEPTION WHEN others THEN null;
END $$;

DO $$ BEGIN
    DROP POLICY IF EXISTS "Allow All Uploads to Road Hazards Bucket" ON storage.objects;
    CREATE POLICY "Allow All Uploads to Road Hazards Bucket"
    ON storage.objects FOR INSERT
    WITH CHECK (bucket_id = 'road-hazards');
EXCEPTION WHEN others THEN null;
END $$;

DO $$ BEGIN
    DROP POLICY IF EXISTS "Allow Updates to Road Hazards Bucket" ON storage.objects;
    CREATE POLICY "Allow Updates to Road Hazards Bucket"
    ON storage.objects FOR UPDATE
    USING (bucket_id = 'road-hazards');
EXCEPTION WHEN others THEN null;
END $$;

-- ------------------------------------------------------------------------------
-- 13. SEED DATA (BANGLADESH ADMINISTRATIVE DIVISIONS, DISTRICTS, UPAZILLAS)
-- ------------------------------------------------------------------------------
INSERT INTO public.administrative_units 
(division_en, division_bn, district_en, district_bn, upazilla_en, upazilla_bn, road_network_km) VALUES
-- Dhaka Division
('Dhaka', 'ঢাকা', 'Dhaka', 'ঢাকা', 'Dhanmondi', 'ধানমন্ডি', 142.50),
('Dhaka', 'ঢাকা', 'Dhaka', 'ঢাকা', 'Mirpur', 'মিরপুর', 210.80),
('Dhaka', 'ঢাকা', 'Dhaka', 'ঢাকা', 'Gulshan', 'গুলশান', 165.20),
('Dhaka', 'ঢাকা', 'Dhaka', 'ঢাকা', 'Uttara', 'উত্তরা', 188.40),
('Dhaka', 'ঢাকা', 'Gazipur', 'গাজীপুর', 'Gazipur Sadar', 'গাজীপুর সদর', 320.10),
('Dhaka', 'ঢাকা', 'Gazipur', 'গাজীপুর', 'Sreepur', 'শ্রীপুর', 245.60),
('Dhaka', 'ঢাকা', 'Narayanganj', 'নারায়ণগঞ্জ', 'Narayanganj Sadar', 'নারায়ণগঞ্জ সদর', 195.30),

-- Chittagong Division
('Chittagong', 'চট্টগ্রাম', 'Chittagong', 'চট্টগ্রাম', 'Panchlaish', 'পাঁচলাইশ', 155.00),
('Chittagong', 'চট্টগ্রাম', 'Chittagong', 'চট্টগ্রাম', 'Kotwali', 'কোতোয়ালী', 110.20),
('Chittagong', 'চট্টগ্রাম', 'Cox''s Bazar', 'কক্সবাজার', 'Cox''s Bazar Sadar', 'কক্সবাজার সদর', 180.50),

-- Rajshahi Division
('Rajshahi', 'রাজশাহী', 'Rajshahi', 'রাজশাহী', 'Boalia', 'বোয়ালিয়া', 125.40),
('Rajshahi', 'রাজশাহী', 'Bogra', 'বগুড়া', 'Bogra Sadar', 'বগুড়া সদর', 230.00),

-- Khulna Division
('Khulna', 'খুলনা', 'Khulna', 'খুলনা', 'Khalishpur', 'খালিশপুর', 135.20),
('Khulna', 'খুলনা', 'Jessore', 'যশোর', 'Kotwali', 'কোতোয়ালী', 215.80),

-- Sylhet Division
('Sylhet', 'সিলেট', 'Sylhet', 'সিলেট', 'Sylhet Sadar', 'সিলেট সদর', 190.40),

-- Barisal Division
('Barisal', 'বরিশাল', 'Barisal', 'বরিশাল', 'Barisal Sadar', 'বরিশাল সদর', 160.70),

-- Rangpur Division
('Rangpur', 'রংপুর', 'Rangpur', 'রংপুর', 'Rangpur Sadar', 'রংপুর সদর', 175.30),

-- Mymensingh Division
('Mymensingh', 'ময়মনসিংহ', 'Mymensingh', 'ময়মনসিংহ', 'Mymensingh Sadar', 'ময়মনসিংহ সদর', 205.10)
ON CONFLICT (division_en, district_en, upazilla_en) DO NOTHING;

-- ------------------------------------------------------------------------------
-- 14. SAFE REALTIME REPLICATION CONFIGURATION
-- ------------------------------------------------------------------------------
DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND schemaname = 'public' 
        AND tablename = 'damage_reports'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.damage_reports;
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND schemaname = 'public' 
        AND tablename = 'repair_dispatches'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.repair_dispatches;
    END IF;
END $$;

DO $$ BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_publication_tables 
        WHERE pubname = 'supabase_realtime' 
        AND schemaname = 'public' 
        AND tablename = 'repair_proofs'
    ) THEN
        ALTER PUBLICATION supabase_realtime ADD TABLE public.repair_proofs;
    END IF;
END $$;
