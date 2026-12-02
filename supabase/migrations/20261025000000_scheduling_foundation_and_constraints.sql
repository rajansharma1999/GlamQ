-- ==============================================================================
-- GlamQ Database Migration: Scheduling Foundation & Concurrency Constraints
-- Migration: 20261025000000_scheduling_foundation_and_constraints.sql
-- Workstream: Gate 3 Unified Scheduling Integrity (Fix 1, Fix 2, Fix 6)
-- Target: PostgreSQL 15+ / Supabase
--
-- Mandatory Boundaries:
-- - Strict SELECT/authoring only. This migration file is created for deployment
--   review and must NOT be applied to live databases without separate authorization.
-- - No financial rules, fee activations, or payment mutations.
-- ==============================================================================

-- ==============================================================================
-- 1. EXTENSION PREFLIGHT & SAFE DECLARATION (Fix 1)
-- ==============================================================================
-- Explicitly declare the requirement for btree_gist extension.
-- Exclusion constraints on (resource_id =, allocated_range &&) require btree_gist
-- to support equality indexing on scalar types within GiST range index trees.
DO $$
BEGIN
    -- Attempt extension installation if the executing role has superuser privileges
    BEGIN
        CREATE EXTENSION IF NOT EXISTS btree_gist;
    EXCEPTION WHEN insufficient_privilege THEN
        RAISE NOTICE 'Notice: Current database deployment role lacks superuser privilege to execute CREATE EXTENSION btree_gist.';
    END;

    -- Verify that the extension is actually installed in pg_extension
    IF NOT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'btree_gist') THEN
        RAISE EXCEPTION 'CRITICAL DEPENDENCY ERROR: PostgreSQL extension "btree_gist" is not installed. '
                        'Scheduling exclusion constraints require btree_gist for GiST range index overlap detection. '
                        'Please run "CREATE EXTENSION btree_gist;" as superuser (postgres role) in the database before applying this migration.';
    END IF;
END;
$$;

-- ==============================================================================
-- 2. IANA TIMEZONE VALIDATION & SHOP TIMEZONE FOUNDATION (Fix 2)
-- ==============================================================================
-- Validates that a string is a supported IANA timezone identifier in PostgreSQL.
CREATE OR REPLACE FUNCTION public.is_valid_iana_timezone(p_tz TEXT)
RETURNS BOOLEAN
LANGUAGE plpgsql
IMMUTABLE
SET search_path = ''
AS $$
BEGIN
    IF p_tz IS NULL OR TRIM(p_tz) = '' THEN
        RETURN false;
    END IF;

    -- Strict IANA structural convention: Area/Location (e.g. Asia/Kolkata, America/New_York) or UTC/GMT.
    -- Rejects numeric offsets (e.g. +05:30), numeric strings (e.g. 123), and bare words without slash.
    IF TRIM(p_tz) !~ '^[A-Za-z][A-Za-z0-9_\-]+(/[A-Za-z0-9_+\-]+)+$' AND TRIM(p_tz) NOT IN ('UTC', 'GMT') THEN
        RETURN false;
    END IF;

    -- Test timestamp conversion in PostgreSQL zoneinfo database
    PERFORM ('2026-01-01 00:00:00+00'::timestamptz AT TIME ZONE TRIM(p_tz));
    RETURN true;
EXCEPTION WHEN OTHERS THEN
    RETURN false;
END;
$$;

COMMENT ON FUNCTION public.is_valid_iana_timezone(TEXT) IS
'Validates whether a string corresponds to a valid, recognized IANA timezone identifier.';

-- Add timezone columns to public.shops
ALTER TABLE public.shops
    ADD COLUMN IF NOT EXISTS timezone TEXT NOT NULL DEFAULT 'Asia/Kolkata',
    ADD COLUMN IF NOT EXISTS timezone_confirmed BOOLEAN NOT NULL DEFAULT false;

-- Enforce that shops.timezone must be a valid IANA timezone
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'chk_shops_valid_iana_timezone'
    ) THEN
        ALTER TABLE public.shops
            ADD CONSTRAINT chk_shops_valid_iana_timezone
            CHECK (public.is_valid_iana_timezone(timezone));
    END IF;
END;
$$;

COMMENT ON COLUMN public.shops.timezone IS
'Authoritative IANA timezone for the physical shop (e.g., Asia/Kolkata). Used for queue date boundaries, opening hours, and shift calculations.';

COMMENT ON COLUMN public.shops.timezone_confirmed IS
'Whether the shop owner has explicitly verified and confirmed this timezone. Existing shops defaulted to Asia/Kolkata have false until confirmed.';

-- ==============================================================================
-- 3. SCHEDULING DOMAIN MODEL & TABLES (Fix 1, Fix 6)
-- ==============================================================================

-- 3.1 Shop Resources (Stylists, Chairs, Rooms, Equipment)
CREATE TABLE IF NOT EXISTS public.shop_resources (
    id TEXT PRIMARY KEY DEFAULT ('res_' || substr(md5(random()::text || clock_timestamp()::text), 1, 16)),
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE RESTRICT,
    name TEXT NOT NULL CHECK (length(trim(name)) > 0),
    resource_type TEXT NOT NULL DEFAULT 'stylist' CHECK (resource_type IN ('stylist', 'chair', 'room', 'equipment')),
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_shop_resources_shop_name UNIQUE (shop_id, name)
);

CREATE INDEX IF NOT EXISTS idx_shop_resources_shop_active ON public.shop_resources(shop_id, is_active);

COMMENT ON TABLE public.shop_resources IS
'Physical and personnel resources (stylists, chairs) capable of being allocated to customer bookings.';

-- 3.2 Resource Service Capabilities (Which resources can perform which services)
CREATE TABLE IF NOT EXISTS public.shop_resource_services (
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    resource_id TEXT NOT NULL REFERENCES public.shop_resources(id) ON DELETE CASCADE,
    service_id TEXT NOT NULL REFERENCES public.services(id) ON DELETE CASCADE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (resource_id, service_id)
);

CREATE INDEX IF NOT EXISTS idx_shop_resource_services_service ON public.shop_resource_services(service_id);

COMMENT ON TABLE public.shop_resource_services IS
'Maps shop resources to the services they are qualified to perform.';

-- 3.3 Shop Operating Hours (Weekly recurring schedule)
CREATE TABLE IF NOT EXISTS public.shop_operating_hours (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    day_of_week INT NOT NULL CHECK (day_of_week BETWEEN 0 AND 6), -- 0 = Sunday, 1 = Monday, ..., 6 = Saturday
    opening_time TIME NOT NULL,
    closing_time TIME NOT NULL,
    is_closed BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_shop_hours_order CHECK (is_closed = true OR opening_time < closing_time),
    CONSTRAINT uq_shop_operating_hours_day UNIQUE (shop_id, day_of_week)
);

CREATE INDEX IF NOT EXISTS idx_shop_operating_hours_shop ON public.shop_operating_hours(shop_id);

COMMENT ON TABLE public.shop_operating_hours IS
'Regular weekly operational schedule for each shop in its local shop timezone.';

-- 3.4 Shop Schedule Overrides (Holidays, emergency closures, altered hours)
CREATE TABLE IF NOT EXISTS public.shop_schedule_overrides (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    override_date DATE NOT NULL,
    opening_time TIME,
    closing_time TIME,
    is_closed BOOLEAN NOT NULL DEFAULT true,
    reason TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_override_hours CHECK (is_closed = true OR (opening_time IS NOT NULL AND closing_time IS NOT NULL AND opening_time < closing_time)),
    CONSTRAINT uq_shop_schedule_overrides_date UNIQUE (shop_id, override_date)
);

CREATE INDEX IF NOT EXISTS idx_shop_schedule_overrides_shop_date ON public.shop_schedule_overrides(shop_id, override_date);

COMMENT ON TABLE public.shop_schedule_overrides IS
'Date-specific overrides to shop operating hours (holidays, special closures, split hours).';

-- 3.5 Resource Shifts (Working shifts for individual staff/resources)
CREATE TABLE IF NOT EXISTS public.shop_resource_shifts (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    resource_id TEXT NOT NULL REFERENCES public.shop_resources(id) ON DELETE CASCADE,
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    day_of_week INT NOT NULL CHECK (day_of_week BETWEEN 0 AND 6),
    start_time TIME NOT NULL,
    end_time TIME NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_shift_times CHECK (start_time < end_time)
);

CREATE INDEX IF NOT EXISTS idx_shop_resource_shifts_lookup ON public.shop_resource_shifts(resource_id, day_of_week);

COMMENT ON TABLE public.shop_resource_shifts IS
'Working shifts for individual resources per day of week in shop-local time.';

-- 3.6 Booking Assigned Resources & Exclusion Constraints (Fix 1)
CREATE TABLE IF NOT EXISTS public.booking_assigned_resources (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id TEXT NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE RESTRICT,
    resource_id TEXT NOT NULL REFERENCES public.shop_resources(id) ON DELETE RESTRICT,
    service_item_id TEXT REFERENCES public.booking_service_items(id) ON DELETE RESTRICT,
    service_id TEXT NOT NULL REFERENCES public.services(id) ON DELETE RESTRICT,
    allocated_range TSTZRANGE NOT NULL,
    allocation_status TEXT NOT NULL DEFAULT 'active' CHECK (allocation_status IN ('active', 'rescheduling', 'cancelled', 'completed')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    -- Invariant: Finite, non-empty, half-open interval [start, end)
    CONSTRAINT chk_allocated_range_finite_half_open CHECK (
        NOT isempty(allocated_range) AND
        lower_inc(allocated_range) AND
        NOT upper_inc(allocated_range) AND
        lower(allocated_range) IS NOT NULL AND
        upper(allocated_range) IS NOT NULL AND
        lower(allocated_range) < upper(allocated_range)
    )
);

CREATE INDEX IF NOT EXISTS idx_booking_assigned_resources_booking ON public.booking_assigned_resources(booking_id);
CREATE INDEX IF NOT EXISTS idx_booking_assigned_resources_shop ON public.booking_assigned_resources(shop_id);

-- GiST Exclusion Constraint: Conflicting active resource allocations are physically rejected by PostgreSQL.
-- Adjacent appointments ([10:00, 10:30) and [10:30, 11:00)) have empty intersection and are NOT rejected.
-- Inactive allocations (cancelled, completed) do NOT block active bookings.
-- DEFERRABLE INITIALLY IMMEDIATE allows atomic multi-row rescheduling within a single transaction.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint WHERE conname = 'exc_no_overlapping_active_resource_allocations'
    ) THEN
        ALTER TABLE public.booking_assigned_resources
            ADD CONSTRAINT exc_no_overlapping_active_resource_allocations
            EXCLUDE USING gist (
                resource_id WITH =,
                allocated_range WITH &&
            ) WHERE (allocation_status = 'active')
            DEFERRABLE INITIALLY IMMEDIATE;
    END IF;
END;
$$;

COMMENT ON TABLE public.booking_assigned_resources IS
'Temporal resource allocations for bookings. Protected by a GiST exclusion constraint preventing double-booking.';

-- 3.7 Booking Migration Reconciliation Table (Fix 4, Fix 6)
CREATE TABLE IF NOT EXISTS public.booking_migration_reconciliation (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    booking_id TEXT NOT NULL REFERENCES public.bookings(id) ON DELETE RESTRICT,
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE RESTRICT,
    reason_code TEXT NOT NULL,
    review_status TEXT NOT NULL DEFAULT 'pending_review' CHECK (review_status IN ('pending_review', 'resolved', 'dismissed')),
    audit_metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    resolved_at TIMESTAMPTZ,
    resolved_by UUID,
    resolution_notes TEXT,
    CONSTRAINT uq_booking_reconciliation_booking_reason UNIQUE (booking_id, reason_code)
);

CREATE INDEX IF NOT EXISTS idx_booking_reconciliation_shop_status ON public.booking_migration_reconciliation(shop_id, review_status);

COMMENT ON TABLE public.booking_migration_reconciliation IS
'Auditable quarantine and review registry for ambiguous legacy bookings (zero customer PII).';

-- ==============================================================================
-- 4. ROW LEVEL SECURITY (RLS) & PRIVILEGE REVOCATIONS (Fix 5, Fix 6)
-- ==============================================================================

-- Enable RLS across all new scheduling tables
ALTER TABLE public.shop_resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_resource_services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_operating_hours ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_schedule_overrides ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.shop_resource_shifts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_assigned_resources ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_migration_reconciliation ENABLE ROW LEVEL SECURITY;

-- 4.1 Shop Resources Policies
DROP POLICY IF EXISTS "Public read active shop resources" ON public.shop_resources;
CREATE POLICY "Public read active shop resources"
    ON public.shop_resources FOR SELECT
    USING (is_active = true OR EXISTS (
        SELECT 1 FROM public.shops s
        WHERE s.id = shop_resources.shop_id AND s.owner_id = (SELECT auth.uid())
    ));

-- 4.2 Shop Resource Services Policies
DROP POLICY IF EXISTS "Public read shop resource services" ON public.shop_resource_services;
CREATE POLICY "Public read shop resource services"
    ON public.shop_resource_services FOR SELECT
    USING (true);

-- 4.3 Shop Operating Hours Policies
DROP POLICY IF EXISTS "Public read shop operating hours" ON public.shop_operating_hours;
CREATE POLICY "Public read shop operating hours"
    ON public.shop_operating_hours FOR SELECT
    USING (true);

-- 4.4 Shop Schedule Overrides Policies
DROP POLICY IF EXISTS "Public read shop schedule overrides" ON public.shop_schedule_overrides;
CREATE POLICY "Public read shop schedule overrides"
    ON public.shop_schedule_overrides FOR SELECT
    USING (true);

-- 4.5 Shop Resource Shifts Policies
DROP POLICY IF EXISTS "Public read shop resource shifts" ON public.shop_resource_shifts;
CREATE POLICY "Public read shop resource shifts"
    ON public.shop_resource_shifts FOR SELECT
    USING (true);

-- 4.6 Booking Assigned Resources Policies
DROP POLICY IF EXISTS "Customer or Shop Owner read assigned resources" ON public.booking_assigned_resources;
CREATE POLICY "Customer or Shop Owner read assigned resources"
    ON public.booking_assigned_resources FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.bookings b
            WHERE b.id = booking_assigned_resources.booking_id
              AND (
                  b.customer_id = (SELECT auth.uid())
                  OR EXISTS (
                      SELECT 1 FROM public.shops s
                      WHERE s.id = b.shop_id AND s.owner_id = (SELECT auth.uid())
                  )
              )
        )
    );

-- 4.7 Booking Migration Reconciliation Policies
DROP POLICY IF EXISTS "Shop Owner or Admin read reconciliation" ON public.booking_migration_reconciliation;
CREATE POLICY "Shop Owner or Admin read reconciliation"
    ON public.booking_migration_reconciliation FOR SELECT
    USING (
        EXISTS (
            SELECT 1 FROM public.shops s
            WHERE s.id = booking_migration_reconciliation.shop_id AND s.owner_id = (SELECT auth.uid())
        )
        OR EXISTS (
            SELECT 1 FROM public.platform_admins pa
            WHERE pa.user_id = (SELECT auth.uid())
        )
    );

-- 4.8 Direct Table Mutation Revocations (Strict Server-Authoritative Model)
-- Revoke all direct writes from anon and authenticated. Mutations must occur strictly via SECURITY DEFINER RPCs.
REVOKE INSERT, UPDATE, DELETE ON public.shop_resources FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.shop_resource_services FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.shop_operating_hours FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.shop_schedule_overrides FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.shop_resource_shifts FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.booking_assigned_resources FROM PUBLIC, anon, authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.booking_migration_reconciliation FROM PUBLIC, anon, authenticated;

-- Grant SELECT only to authenticated and anon
GRANT SELECT ON public.shop_resources TO authenticated, anon;
GRANT SELECT ON public.shop_resource_services TO authenticated, anon;
GRANT SELECT ON public.shop_operating_hours TO authenticated, anon;
GRANT SELECT ON public.shop_schedule_overrides TO authenticated, anon;
GRANT SELECT ON public.shop_resource_shifts TO authenticated, anon;
GRANT SELECT ON public.booking_assigned_resources TO authenticated, anon;
GRANT SELECT ON public.booking_migration_reconciliation TO authenticated;
