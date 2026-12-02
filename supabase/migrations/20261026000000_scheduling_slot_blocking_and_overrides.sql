-- ==============================================================================
-- GlamQ Database Migration: Shop-Owner Intra-Day Slot Blocking & Interval Overrides
-- Migration: 20261026000000_scheduling_slot_blocking_and_overrides.sql
-- Status: PROSPECTIVE / UNAPPLIED (Authored for review; DO NOT apply without approval)
--
-- Architectural Background & Design:
-- 1. In migration 20261025000000, public.shop_schedule_overrides was introduced with
--    CONSTRAINT uq_shop_schedule_overrides_date UNIQUE (shop_id, override_date).
--    This cleanly supports full-day closures (is_closed = true) and
--    altered daily opening/closing windows on a per-calendar-date granularity.
-- 2. For fine-grained intra-day slot blocking (e.g. 15-to-60 minute intervals for
--    lunch breaks, staff training, equipment sanitization, or emergency closures),
--    this migration defines public.shop_blocked_intervals.
-- 3. Concurrency & Integrity:
--    - Uses btree_gist extension for PostgreSQL GiST exclusion constraints preventing
--      overlapping blocks for the same shop (or resource).
--    - Server RPC block_shop_time_slot enforces Tier 1 shop-level lock (FOR UPDATE),
--      checks for existing active customer bookings using service_duration_minutes,
--      and behaves idempotently on duplicate block requests for the same interval.
--    - Server RPC unblock_shop_time_slot supports both UUID and interval bounds,
--      returning idempotent success if the slot is already unblocked.
-- ==============================================================================

-- 0. ENABLE EXTENSION FOR MULTI-COLUMN GIST EXCLUSION CONSTRAINTS
CREATE EXTENSION IF NOT EXISTS btree_gist;

-- 1. SHOP BLOCKED INTERVALS TABLE
CREATE TABLE IF NOT EXISTS public.shop_blocked_intervals (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    resource_id TEXT REFERENCES public.shop_resources(id) ON DELETE CASCADE,
    blocked_range TSTZRANGE NOT NULL,
    start_time TIMESTAMPTZ NOT NULL,
    end_time TIMESTAMPTZ NOT NULL,
    reason TEXT NOT NULL CHECK (length(trim(reason)) >= 2),
    created_by UUID REFERENCES auth.users(id),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_blocked_interval_bounds CHECK (start_time < end_time),
    CONSTRAINT chk_blocked_range_consistency CHECK (blocked_range = tstzrange(start_time, end_time, '[)')),
    CONSTRAINT uq_shop_blocked_intervals_shop_exclude EXCLUDE USING gist (shop_id WITH =, blocked_range WITH &&) WHERE (resource_id IS NULL),
    CONSTRAINT uq_shop_blocked_intervals_res_exclude EXCLUDE USING gist (shop_id WITH =, resource_id WITH =, blocked_range WITH &&) WHERE (resource_id IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS idx_shop_blocked_intervals_shop ON public.shop_blocked_intervals(shop_id);
CREATE INDEX IF NOT EXISTS idx_shop_blocked_intervals_range ON public.shop_blocked_intervals USING gist (blocked_range);
CREATE INDEX IF NOT EXISTS idx_shop_blocked_intervals_start ON public.shop_blocked_intervals(shop_id, start_time);

COMMENT ON TABLE public.shop_blocked_intervals IS
'Stores intra-day arbitrary time interval blocks created by shop owners with GiST overlap protection.';

-- 2. ENABLE ROW LEVEL SECURITY
ALTER TABLE public.shop_blocked_intervals ENABLE ROW LEVEL SECURITY;

-- 3. RLS POLICIES
-- Anyone authenticated or anonymous can view blocked intervals (needed by booking and explore flows)
CREATE POLICY "Public read shop blocked intervals"
    ON public.shop_blocked_intervals FOR SELECT
    TO authenticated, anon
    USING (true);

-- Only verified shop owners can insert blocked intervals for their own salon
CREATE POLICY "Shop owners insert blocked intervals"
    ON public.shop_blocked_intervals FOR INSERT
    TO authenticated
    WITH CHECK (
        shop_id IN (
            SELECT id FROM public.shops
            WHERE owner_id IS NOT NULL AND owner_id = (SELECT auth.uid())
        )
    );

-- Only verified shop owners can delete blocked intervals for their own salon
CREATE POLICY "Shop owners delete blocked intervals"
    ON public.shop_blocked_intervals FOR DELETE
    TO authenticated
    USING (
        shop_id IN (
            SELECT id FROM public.shops
            WHERE owner_id IS NOT NULL AND owner_id = (SELECT auth.uid())
        )
    );

-- 4. AUTHORIZED RPC: block_shop_time_slot
CREATE OR REPLACE FUNCTION public.block_shop_time_slot(
    p_shop_id TEXT,
    p_start_time TIMESTAMPTZ,
    p_end_time TIMESTAMPTZ,
    p_reason TEXT,
    p_resource_id TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_shop RECORD;
    v_existing_block RECORD;
    v_new_block RECORD;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    IF p_start_time IS NULL OR p_end_time IS NULL OR p_start_time >= p_end_time THEN
        RAISE EXCEPTION 'Invalid time bounds: start_time must be strictly before end_time.';
    END IF;

    IF p_reason IS NULL OR trim(p_reason) = '' THEN
        RAISE EXCEPTION 'A reason is required when blocking a time slot.';
    END IF;

    -- Tier 1 Lock: Shop record serialized first in lock hierarchy
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Shop % not found.', p_shop_id;
    END IF;

    IF v_shop.owner_id IS NULL OR v_shop.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own shop %.', p_shop_id;
    END IF;

    -- Idempotency Check: Exact match on (shop_id, resource_id, start_time, end_time)
    SELECT * INTO v_existing_block
    FROM public.shop_blocked_intervals
    WHERE shop_id = p_shop_id
      AND ((p_resource_id IS NULL AND resource_id IS NULL) OR resource_id = p_resource_id)
      AND start_time = p_start_time
      AND end_time = p_end_time
    FOR UPDATE;

    IF FOUND THEN
        -- Safely update reason and return existing block idempotently
        UPDATE public.shop_blocked_intervals
        SET reason = trim(p_reason), updated_at = now()
        WHERE id = v_existing_block.id
        RETURNING * INTO v_new_block;

        RETURN to_jsonb(v_new_block);
    END IF;

    -- Check for overlapping active customer bookings in the requested block range using verified column service_duration_minutes
    IF EXISTS (
        SELECT 1 FROM public.bookings
        WHERE shop_id = p_shop_id
          AND booking_status IN ('pending', 'confirmed', 'in_progress')
          AND scheduled_time < p_end_time
          AND (scheduled_time + (service_duration_minutes || ' minutes')::interval) > p_start_time
    ) THEN
        RAISE EXCEPTION 'Cannot block interval: One or more active customer bookings already exist in this time range.';
    END IF;

    -- Check for overlapping blocked intervals with different bounds
    IF EXISTS (
        SELECT 1 FROM public.shop_blocked_intervals
        WHERE shop_id = p_shop_id
          AND ((p_resource_id IS NULL) OR (resource_id IS NULL) OR (resource_id = p_resource_id))
          AND blocked_range && tstzrange(p_start_time, p_end_time, '[)')
    ) THEN
        RAISE EXCEPTION 'Cannot block interval: The selected interval overlaps with an existing blocked interval.';
    END IF;

    INSERT INTO public.shop_blocked_intervals (
        shop_id,
        resource_id,
        blocked_range,
        start_time,
        end_time,
        reason,
        created_by,
        created_at,
        updated_at
    ) VALUES (
        p_shop_id,
        p_resource_id,
        tstzrange(p_start_time, p_end_time, '[)'),
        p_start_time,
        p_end_time,
        trim(p_reason),
        v_caller_id,
        now(),
        now()
    )
    RETURNING * INTO v_new_block;

    RETURN to_jsonb(v_new_block);
END;
$$;

REVOKE ALL ON FUNCTION public.block_shop_time_slot(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.block_shop_time_slot(TEXT, TIMESTAMPTZ, TIMESTAMPTZ, TEXT, TEXT) TO authenticated;

-- 5. AUTHORIZED RPC: unblock_shop_time_slot
CREATE OR REPLACE FUNCTION public.unblock_shop_time_slot(
    p_block_id TEXT,
    p_shop_id TEXT DEFAULT NULL,
    p_start_time TIMESTAMPTZ DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_block RECORD;
    v_uuid UUID;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Attempt parsing p_block_id as UUID
    BEGIN
        v_uuid := p_block_id::uuid;
    EXCEPTION WHEN OTHERS THEN
        v_uuid := NULL;
    END;

    IF v_uuid IS NOT NULL THEN
        SELECT b.*, s.owner_id
        INTO v_block
        FROM public.shop_blocked_intervals b
        JOIN public.shops s ON s.id = b.shop_id
        WHERE b.id = v_uuid
        FOR UPDATE OF b;
    ELSIF p_shop_id IS NOT NULL AND p_start_time IS NOT NULL THEN
        SELECT b.*, s.owner_id
        INTO v_block
        FROM public.shop_blocked_intervals b
        JOIN public.shops s ON s.id = b.shop_id
        WHERE b.shop_id = p_shop_id AND b.start_time = p_start_time
        FOR UPDATE OF b;
    ELSE
        SELECT b.*, s.owner_id
        INTO v_block
        FROM public.shop_blocked_intervals b
        JOIN public.shops s ON s.id = b.shop_id
        WHERE b.id::text = p_block_id
        FOR UPDATE OF b;
    END IF;

    -- Idempotent fast-path: If the interval does not exist or was already deleted, return success
    IF v_block.id IS NULL THEN
        RETURN jsonb_build_object('success', true, 'unblocked_id', p_block_id, 'already_unblocked', true);
    END IF;

    IF v_block.owner_id IS NULL OR v_block.owner_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop associated with this blocked interval.';
    END IF;

    DELETE FROM public.shop_blocked_intervals WHERE id = v_block.id;

    RETURN jsonb_build_object('success', true, 'unblocked_id', v_block.id);
END;
$$;

REVOKE ALL ON FUNCTION public.unblock_shop_time_slot(TEXT, TEXT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unblock_shop_time_slot(TEXT, TEXT, TIMESTAMPTZ) TO authenticated;

-- 6. RPC: fetch_shop_blocked_intervals
CREATE OR REPLACE FUNCTION public.fetch_shop_blocked_intervals(
    p_shop_id TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
BEGIN
    RETURN COALESCE(
        (
            SELECT jsonb_agg(to_jsonb(b) ORDER BY b.start_time ASC)
            FROM public.shop_blocked_intervals b
            WHERE b.shop_id = p_shop_id
        ),
        '[]'::jsonb
    );
END;
$$;

REVOKE ALL ON FUNCTION public.fetch_shop_blocked_intervals(TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fetch_shop_blocked_intervals(TEXT) TO authenticated, anon;
