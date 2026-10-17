-- ==============================================================================
-- GlamQ Database Migration: Booking Security Hardening, RLS & Server Authoritative RPCs
-- Migration: 20261011000001_booking_security_hardening.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- Audit Findings Addressed:
-- F-01: Establishes strict authenticated-only RLS; denies all unauthenticated access to bookings.
-- F-02: create_customer_booking enforces server-authoritative pricing/duration from public.services.
-- F-03: Revokes direct table UPDATE/INSERT/DELETE privileges on bookings & line items.
-- F-04: Enforces non-null, validated idempotency tokens, null-safe caller & shop checks, and concurrency handling.
-- F-05: Strict Row Level Security policies ensure customer and shop-owner data isolation.
-- F-06: Sets explicit search_path = '' on all SECURITY DEFINER functions with fully-qualified objects.
-- F-07: Uses 128-bit RFC 4122 v4 UUIDs (gen_random_uuid()) for line items to prevent PK collisions.
-- F-08: cancel_customer_booking and cancel_shop_booking enforce server-authoritative ₹0/₹2 fees & lifecycle guards.
-- Catalog: Restricts seeding exclusively to MVP categories (Hair & Skin, Clothing, Auto Care; no SPA).
--          Protected by ON CONFLICT DO NOTHING to preserve owner-managed prices on seed reruns.
-- ==============================================================================

-- 0. FORWARD MIGRATION SCHEMA ENSURE
-- Guarantees compatibility if applied against an existing database baseline
ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS request_hash TEXT;
ALTER TABLE public.bookings ADD COLUMN IF NOT EXISTS queue_date DATE;

-- Backfill queue_date for existing rows using Asia/Kolkata operational timezone
UPDATE public.bookings
SET queue_date = (scheduled_time AT TIME ZONE 'Asia/Kolkata')::date
WHERE queue_date IS NULL;

-- Set default on queue_date
ALTER TABLE public.bookings ALTER COLUMN queue_date SET DEFAULT CURRENT_DATE;

-- Safely resolve any legacy mock duplicate tokens before enforcing unique index
DO $$
DECLARE
    r RECORD;
    v_curr_shop TEXT := NULL;
    v_curr_date DATE := NULL;
    v_seq INT := 100;
BEGIN
    FOR r IN (
        SELECT shop_id, queue_date, token, array_agg(id ORDER BY created_at, id) AS ids
        FROM public.bookings
        WHERE queue_date IS NOT NULL
        GROUP BY shop_id, queue_date, token
        HAVING count(*) > 1
        ORDER BY shop_id, queue_date, token
    ) LOOP
        -- Reset sequence starting point when moving to a new (shop_id, queue_date) scope
        IF r.shop_id IS DISTINCT FROM v_curr_shop OR r.queue_date IS DISTINCT FROM v_curr_date THEN
            v_curr_shop := r.shop_id;
            v_curr_date := r.queue_date;
            v_seq := 100;
        END IF;

        FOR i IN 2..array_length(r.ids, 1) LOOP
            -- Advance sequence past any existing token on this shop and queue_date to prevent collisions
            WHILE EXISTS (
                SELECT 1 FROM public.bookings
                WHERE shop_id = r.shop_id
                  AND queue_date = r.queue_date
                  AND token = '#Q-LEGACY-' || v_seq
            ) LOOP
                v_seq := v_seq + 1;
            END LOOP;

            UPDATE public.bookings
            SET token = '#Q-LEGACY-' || v_seq
            WHERE id = r.ids[i];

            v_seq := v_seq + 1;
        END LOOP;
    END LOOP;
END $$;

CREATE INDEX IF NOT EXISTS idx_bookings_queue_date ON public.bookings(queue_date);
CREATE UNIQUE INDEX IF NOT EXISTS uq_bookings_shop_queue_date_token ON public.bookings (shop_id, queue_date, token);

-- Safe legacy request_hash backfill: Reconstruct canonical fingerprint from persisted records & line items
UPDATE public.bookings b
SET request_hash = md5(jsonb_build_object(
    'shop_id', TRIM(b.shop_id),
    'customer_name', COALESCE(NULLIF(TRIM(b.customer_name), ''), 'Customer'),
    'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(b.customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
    'stylist_name', COALESCE(NULLIF(TRIM(b.stylist_name), ''), 'Assigned Stylist'),
    'scheduled_time', to_char(b.scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
    'payment_method', b.payment_method,
    'items', COALESCE(
        (
            SELECT jsonb_agg(
                jsonb_build_object(
                    'service_id', TRIM(bsi.service_id),
                    'stylist_name', COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), NULLIF(TRIM(b.stylist_name), ''), 'Assigned Stylist')
                )
                ORDER BY TRIM(bsi.service_id), COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), '')
            )
            FROM public.booking_service_items bsi
            WHERE bsi.booking_id = b.id
        ),
        '[]'::jsonb
    )
)::text)
WHERE b.request_hash IS NULL;

-- 1. DROP LEGACY OR DRAFT POLICIES IF PRESENT
DROP POLICY IF EXISTS "Customers view own bookings" ON public.bookings;
DROP POLICY IF EXISTS "Customers cancel own booking" ON public.bookings;
DROP POLICY IF EXISTS "Shop owners view shop bookings" ON public.bookings;
DROP POLICY IF EXISTS "Shop owners update shop bookings" ON public.bookings;
DROP POLICY IF EXISTS "View booking service items if booking visible" ON public.booking_service_items;

-- 2. HARDEN TABLE PRIVILEGES (MINIMUM PRIVILEGE PRINCIPLE)
-- Revoke all table mutations from PUBLIC, anon, and authenticated
REVOKE ALL ON TABLE public.bookings FROM PUBLIC, anon;
REVOKE ALL ON TABLE public.booking_service_items FROM PUBLIC, anon;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.bookings FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.booking_service_items FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.shops FROM anon;
REVOKE INSERT, UPDATE, DELETE ON TABLE public.services FROM anon;

-- Allow authenticated users to SELECT only what RLS permits
GRANT SELECT ON TABLE public.bookings TO authenticated;
GRANT SELECT ON TABLE public.booking_service_items TO authenticated;
GRANT SELECT ON TABLE public.shops TO anon, authenticated;
GRANT SELECT ON TABLE public.services TO anon, authenticated;

-- 3. STRICT ROW LEVEL SECURITY POLICIES (AUTHENTICATED ONLY)

-- Policy 1: Authenticated customers can view ONLY bookings where customer_id matches their UID
CREATE POLICY "Customers view own bookings"
    ON public.bookings FOR SELECT
    TO authenticated
    USING (
        customer_id IS NOT NULL
        AND customer_id = (SELECT auth.uid())
    );

-- Policy 2: Verified shop owners can view ONLY bookings for shops they own
CREATE POLICY "Shop owners view shop bookings"
    ON public.bookings FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.shops
            WHERE shops.id = bookings.shop_id
              AND shops.owner_id IS NOT NULL
              AND shops.owner_id = (SELECT auth.uid())
        )
    );

-- Policy 3: Booking line items are visible ONLY if the parent booking is visible
CREATE POLICY "View booking service items if booking visible"
    ON public.booking_service_items FOR SELECT
    TO authenticated
    USING (
        EXISTS (
            SELECT 1 FROM public.bookings
            WHERE bookings.id = booking_service_items.booking_id
              AND (
                  (bookings.customer_id IS NOT NULL AND bookings.customer_id = (SELECT auth.uid()))
                  OR EXISTS (
                      SELECT 1 FROM public.shops
                      WHERE shops.id = bookings.shop_id
                        AND shops.owner_id IS NOT NULL
                        AND shops.owner_id = (SELECT auth.uid())
                  )
              )
        )
    );

-- 4. HARDENED AUTHORITATIVE BOOKING CREATION RPC
CREATE OR REPLACE FUNCTION public.create_customer_booking(
    p_idempotency_key TEXT,
    p_shop_id TEXT,
    p_shop_name TEXT,
    p_shop_address TEXT,
    p_customer_name TEXT,
    p_customer_phone TEXT,
    p_items JSONB, -- Array of objects: [{service_id: '...', stylist_name: '...'}]
    p_scheduled_time TIMESTAMPTZ,
    p_payment_method TEXT DEFAULT 'directToShop',
    p_stylist_name TEXT DEFAULT 'Assigned Stylist'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_existing_booking RECORD;
    v_booking_id TEXT;
    v_token TEXT;
    v_token_num INT;
    v_queue_date DATE;
    v_item JSONB;
    v_service_id TEXT;
    v_service RECORD;
    v_total_price BIGINT := 0;
    v_total_duration INT := 0;
    v_combined_service_name TEXT := '';
    v_item_count INT;
    v_created_booking RECORD;
    v_shop RECORD;
    v_result JSONB;
    v_resolved_items JSONB := '[]'::jsonb;
    v_canonical_payload JSONB;
    v_request_hash TEXT;
    v_expected_hash TEXT;
    v_initial_booking_status TEXT;
    v_initial_payment_status TEXT;
BEGIN
    -- 1. Caller Authentication Guard: Strictly require authenticated caller
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required: Anonymous callers cannot create bookings.';
    END IF;

    -- 2. Idempotency Key Validation: Must be non-null, non-empty, and max 128 characters
    IF p_idempotency_key IS NULL OR TRIM(p_idempotency_key) = '' THEN
        RAISE EXCEPTION 'Idempotency key is required.';
    END IF;
    IF LENGTH(p_idempotency_key) > 128 THEN
        RAISE EXCEPTION 'Idempotency key exceeds maximum length of 128 characters.';
    END IF;

    -- 3. Scheduled Time Validation
    IF p_scheduled_time IS NULL THEN
        RAISE EXCEPTION 'scheduled_time is required.';
    END IF;

    -- 4. Payment Method Eligibility Validation
    IF p_payment_method IS NULL OR p_payment_method NOT IN ('directToShop', 'glamQCollected') THEN
        RAISE EXCEPTION 'Invalid payment method: %. Supported methods are directToShop and glamQCollected.', p_payment_method;
    END IF;

    -- 5. Validate input items count (1 to 20 items, non-null JSON array)
    IF p_items IS NULL OR jsonb_typeof(p_items) != 'array' THEN
        RAISE EXCEPTION 'p_items must be a non-null JSON array.';
    END IF;

    v_item_count := jsonb_array_length(p_items);
    IF v_item_count = 0 THEN
        RAISE EXCEPTION 'Cannot create a booking with an empty service list.';
    END IF;
    IF v_item_count > 20 THEN
        RAISE EXCEPTION 'Exceeded maximum allowable services per booking (maximum 20).';
    END IF;

    -- 6. Compute Comprehensive Canonical Request Fingerprint
    -- Normalizes all booking inputs: shop, customer name/phone, stylist, scheduled time (UTC ISO), payment method, and sorted service items
    v_canonical_payload := jsonb_build_object(
        'shop_id', TRIM(p_shop_id),
        'customer_name', COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
        'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(p_customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
        'stylist_name', COALESCE(NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
        'scheduled_time', to_char(p_scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
        'payment_method', p_payment_method,
        'items', (
            SELECT jsonb_agg(
                jsonb_build_object(
                    'service_id', TRIM(elem->>'service_id'),
                    'stylist_name', COALESCE(NULLIF(TRIM(elem->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist')
                )
                ORDER BY TRIM(elem->>'service_id'), COALESCE(NULLIF(TRIM(elem->>'stylist_name'), ''), '')
            )
            FROM jsonb_array_elements(p_items) elem
        )
    );
    v_request_hash := md5(v_canonical_payload::text);

    -- 7. Idempotency Check: Return existing booking if key already persisted
    SELECT b.* INTO v_existing_booking
    FROM public.bookings b
    WHERE b.idempotency_key = p_idempotency_key;

    IF FOUND THEN
        -- Null-safe ownership check: Ensure caller owns the existing booking
        IF v_existing_booking.customer_id IS NULL OR v_existing_booking.customer_id != v_caller_id THEN
            RAISE EXCEPTION 'Unauthorized: Idempotency key does not belong to the authenticated caller.';
        END IF;

        -- Shop mismatch guard: Key cannot be reused across different shops
        IF v_existing_booking.shop_id != p_shop_id THEN
            RAISE EXCEPTION 'Idempotency conflict: Existing booking with this key was created for shop %, not %.', v_existing_booking.shop_id, p_shop_id;
        END IF;

        -- Fingerprint verification & safe legacy reconstruction
        IF v_existing_booking.request_hash IS NOT NULL THEN
            v_expected_hash := v_existing_booking.request_hash;
        ELSE
            -- Reconstruct the canonical fingerprint strictly from the persisted database record and its line items
            SELECT md5(jsonb_build_object(
                'shop_id', TRIM(v_existing_booking.shop_id),
                'customer_name', COALESCE(NULLIF(TRIM(v_existing_booking.customer_name), ''), 'Customer'),
                'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(v_existing_booking.customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
                'stylist_name', COALESCE(NULLIF(TRIM(v_existing_booking.stylist_name), ''), 'Assigned Stylist'),
                'scheduled_time', to_char(v_existing_booking.scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
                'payment_method', v_existing_booking.payment_method,
                'items', COALESCE(
                    (
                        SELECT jsonb_agg(
                            jsonb_build_object(
                                'service_id', TRIM(bsi.service_id),
                                'stylist_name', COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), NULLIF(TRIM(v_existing_booking.stylist_name), ''), 'Assigned Stylist')
                            )
                            ORDER BY TRIM(bsi.service_id), COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), '')
                        )
                        FROM public.booking_service_items bsi
                        WHERE bsi.booking_id = v_existing_booking.id
                    ),
                    '[]'::jsonb
                )
            )::text) INTO v_expected_hash;
        END IF;

        IF v_expected_hash != v_request_hash THEN
            RAISE EXCEPTION 'Idempotency conflict: Idempotency key % was already used with different request parameters.', p_idempotency_key;
        END IF;

        -- If legacy booking matched reconstructed hash, backfill the verified hash
        IF v_existing_booking.request_hash IS NULL THEN
            UPDATE public.bookings SET request_hash = v_expected_hash WHERE id = v_existing_booking.id;
        END IF;

        SELECT jsonb_build_object(
            'booking', to_jsonb(v_existing_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_existing_booking.id),
                '[]'::jsonb
            ),
            'is_existing', true
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- 8. Payment Lifecycle Separation:
    -- glamQCollected requires online payment gateway collection; booking remains strictly 'pending' until webhook confirmation.
    -- directToShop confirms slot reservation immediately; customer pays directly at the venue during appointment.
    IF p_payment_method = 'glamQCollected' THEN
        v_initial_booking_status := 'pending';
        v_initial_payment_status := 'pending';
    ELSE
        v_initial_booking_status := 'confirmed';
        v_initial_payment_status := 'pending';
    END IF;

    -- 9. Verify and Lock Shop Record
    -- Serializes queue token generation within the shop and guarantees shop existence
    SELECT * INTO v_shop FROM public.shops WHERE id = p_shop_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Invalid shop: Shop % does not exist in the catalog.', p_shop_id;
    END IF;

    -- 10. Validate items against authoritative public.services with FOR SHARE row locking
    -- Prevents concurrent modification of service prices or durations during the transaction
    FOR v_item IN SELECT * FROM jsonb_array_elements(p_items) LOOP
        v_service_id := v_item->>'service_id';
        IF v_service_id IS NULL OR TRIM(v_service_id) = '' THEN
            RAISE EXCEPTION 'Malformed item: service_id is required.';
        END IF;

        SELECT id, name, price_paise, duration_minutes, category
        INTO v_service
        FROM public.services
        WHERE id = v_service_id AND shop_id = p_shop_id AND is_active = true
        FOR SHARE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'Service % does not exist, is inactive, or does not belong to shop %.', v_service_id, p_shop_id;
        END IF;

        v_total_price := v_total_price + v_service.price_paise;
        v_total_duration := v_total_duration + v_service.duration_minutes;

        IF v_combined_service_name = '' THEN
            v_combined_service_name := v_service.name;
        ELSE
            v_combined_service_name := v_combined_service_name || ' + ' || v_service.name;
        END IF;

        -- Store validated service snapshot for line item persistence
        v_resolved_items := v_resolved_items || jsonb_build_object(
            'service_id', v_service.id,
            'service_name', v_service.name,
            'price_paise', v_service.price_paise,
            'duration_minutes', v_service.duration_minutes,
            'category', v_service.category,
            'stylist_name', COALESCE(NULLIF(TRIM(v_item->>'stylist_name'), ''), NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist')
        );
    END LOOP;

    -- 11. Queue-Token Integrity & Daily Allocation
    -- Operational queue day calculated in Asia/Kolkata (IST, UTC+05:30)
    v_queue_date := (p_scheduled_time AT TIME ZONE 'Asia/Kolkata')::date;

    SELECT COALESCE(COUNT(*), 0) + 1
    INTO v_token_num
    FROM public.bookings
    WHERE shop_id = p_shop_id
      AND queue_date = v_queue_date;

    v_token := '#Q-' || CASE
        WHEN v_token_num < 100 THEN LPAD(v_token_num::TEXT, 2, '0')
        ELSE v_token_num::TEXT
    END;

    -- Collision avoidance loop guarantees uniqueness under all concurrency edge cases
    WHILE EXISTS (
        SELECT 1 FROM public.bookings
        WHERE shop_id = p_shop_id
          AND queue_date = v_queue_date
          AND token = v_token
    ) LOOP
        v_token_num := v_token_num + 1;
        v_token := '#Q-' || CASE
            WHEN v_token_num < 100 THEN LPAD(v_token_num::TEXT, 2, '0')
            ELSE v_token_num::TEXT
        END;
    END LOOP;

    -- Generate high-entropy unique booking ID
    v_booking_id := 'bk-' || EXTRACT(EPOCH FROM clock_timestamp())::BIGINT || '-' || SUBSTRING(gen_random_uuid()::text FROM 1 FOR 6);

    -- 12. Insert primary booking row with authoritative details and safe concurrency catch
    BEGIN
        INSERT INTO public.bookings (
            id,
            idempotency_key,
            request_hash,
            queue_date,
            shop_id,
            shop_name,
            shop_address,
            customer_id,
            customer_name,
            customer_phone,
            token,
            service_name,
            service_duration_minutes,
            stylist_name,
            scheduled_time,
            booking_type,
            booking_status,
            queue_status,
            original_price_paise,
            discount_paise,
            final_price_paise,
            payment_method,
            payment_status,
            is_mock_data
        ) VALUES (
            v_booking_id,
            p_idempotency_key,
            v_request_hash,
            v_queue_date,
            p_shop_id,
            v_shop.name,
            v_shop.address,
            v_caller_id,
            COALESCE(NULLIF(TRIM(p_customer_name), ''), 'Customer'),
            COALESCE(NULLIF(TRIM(p_customer_phone), ''), '+91 00000 00000'),
            v_token,
            v_combined_service_name,
            v_total_duration,
            COALESCE(NULLIF(TRIM(p_stylist_name), ''), 'Assigned Stylist'),
            p_scheduled_time,
            'appointment',
            v_initial_booking_status,
            'notCheckedIn',
            v_total_price,
            0,
            v_total_price,
            p_payment_method,
            v_initial_payment_status,
            false
        ) RETURNING * INTO v_created_booking;
    EXCEPTION
        WHEN unique_violation THEN
            -- Check if this unique_violation was caused specifically by a concurrent insert with p_idempotency_key
            SELECT b.* INTO v_existing_booking
            FROM public.bookings b
            WHERE b.idempotency_key = p_idempotency_key;

            IF FOUND THEN
                -- 1. Caller ownership check (null-safe)
                IF v_existing_booking.customer_id IS NULL OR v_existing_booking.customer_id != v_caller_id THEN
                    RAISE EXCEPTION 'Unauthorized: Idempotency key does not belong to the authenticated caller.';
                END IF;

                -- 2. Shop matching check
                IF v_existing_booking.shop_id != p_shop_id THEN
                    RAISE EXCEPTION 'Idempotency conflict: Existing booking with this key was created for shop %, not %.', v_existing_booking.shop_id, p_shop_id;
                END IF;

                -- 3. Request hash matching check & safe legacy reconstruction
                IF v_existing_booking.request_hash IS NOT NULL THEN
                    v_expected_hash := v_existing_booking.request_hash;
                ELSE
                    SELECT md5(jsonb_build_object(
                        'shop_id', TRIM(v_existing_booking.shop_id),
                        'customer_name', COALESCE(NULLIF(TRIM(v_existing_booking.customer_name), ''), 'Customer'),
                        'customer_phone', regexp_replace(COALESCE(NULLIF(TRIM(v_existing_booking.customer_phone), ''), '+91 00000 00000'), '[\s\-]', '', 'g'),
                        'stylist_name', COALESCE(NULLIF(TRIM(v_existing_booking.stylist_name), ''), 'Assigned Stylist'),
                        'scheduled_time', to_char(v_existing_booking.scheduled_time AT TIME ZONE 'UTC', 'YYYY-MM-DD"T"HH24:MI:SS"Z"'),
                        'payment_method', v_existing_booking.payment_method,
                        'items', COALESCE(
                            (
                                SELECT jsonb_agg(
                                    jsonb_build_object(
                                        'service_id', TRIM(bsi.service_id),
                                        'stylist_name', COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), NULLIF(TRIM(v_existing_booking.stylist_name), ''), 'Assigned Stylist')
                                    )
                                    ORDER BY TRIM(bsi.service_id), COALESCE(NULLIF(TRIM(bsi.stylist_name), ''), '')
                                )
                                FROM public.booking_service_items bsi
                                WHERE bsi.booking_id = v_existing_booking.id
                            ),
                            '[]'::jsonb
                        )
                    )::text) INTO v_expected_hash;
                END IF;

                IF v_expected_hash != v_request_hash THEN
                    RAISE EXCEPTION 'Idempotency conflict: Idempotency key % was already used with different request parameters.', p_idempotency_key;
                END IF;

                IF v_existing_booking.request_hash IS NULL THEN
                    UPDATE public.bookings SET request_hash = v_expected_hash WHERE id = v_existing_booking.id;
                END IF;

                -- 4. Return original booking and line items
                SELECT jsonb_build_object(
                    'booking', to_jsonb(v_existing_booking),
                    'items', COALESCE(
                        (SELECT jsonb_agg(to_jsonb(bsi))
                         FROM public.booking_service_items bsi
                         WHERE bsi.booking_id = v_existing_booking.id),
                        '[]'::jsonb
                    ),
                    'is_existing', true
                ) INTO v_result;
                RETURN v_result;
            ELSE
                -- The unique violation was NOT on p_idempotency_key (e.g. primary key collision or uq_bookings_shop_queue_date_token).
                RAISE;
            END IF;
    END;

    -- 13. Insert line items from validated snapshot with guaranteed collision-free RFC 4122 v4 UUIDs
    FOR v_item IN SELECT * FROM jsonb_array_elements(v_resolved_items) LOOP
        INSERT INTO public.booking_service_items (
            id,
            booking_id,
            service_id,
            service_name,
            price_paise,
            duration_minutes,
            category,
            stylist_name
        ) VALUES (
            'bsi-' || gen_random_uuid()::text,
            v_booking_id,
            v_item->>'service_id',
            v_item->>'service_name',
            (v_item->>'price_paise')::BIGINT,
            (v_item->>'duration_minutes')::INT,
            v_item->>'category',
            v_item->>'stylist_name'
        );
    END LOOP;

    -- 14. Return complete booking JSON
    SELECT jsonb_build_object(
        'booking', to_jsonb(v_created_booking),
        'items', (
            SELECT jsonb_agg(to_jsonb(bsi))
            FROM public.booking_service_items bsi
            WHERE bsi.booking_id = v_booking_id
        ),
        'is_existing', false
    ) INTO v_result;

    RETURN v_result;
END;
$$;

-- 5. SECURE SERVER-SIDE CUSTOMER CANCELLATION RPC (CONCURRENCY-SAFE)
CREATE OR REPLACE FUNCTION public.cancel_customer_booking(
    p_booking_id TEXT,
    p_reason TEXT DEFAULT 'Customer requested cancellation'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_booking RECORD;
    v_cancel_fee BIGINT := 0;
    v_fee_eligible BOOLEAN := false;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required to cancel a booking.';
    END IF;

    -- Concurrency row lock: Prevent race conditions with concurrent cancellations or status updates
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Authorization Guard: Customer must own the booking (null-safe)
    IF v_booking.customer_id IS NULL OR v_booking.customer_id != v_caller_id THEN
        RAISE EXCEPTION 'Unauthorized: You can only cancel your own bookings.';
    END IF;

    -- Idempotent check: If already cancelled, return existing state without duplicate charge or state overwrite
    IF v_booking.booking_status = 'cancelled' THEN
        SELECT jsonb_build_object(
            'booking', to_jsonb(v_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- Valid lifecycle transition guard: Cannot cancel completed or invalid status bookings
    IF v_booking.booking_status NOT IN ('pending', 'confirmed') THEN
        RAISE EXCEPTION 'Booking in status % cannot be cancelled.', v_booking.booking_status;
    END IF;

    -- Valid lifecycle transition guard: Service in progress or completed cannot be cancelled
    IF v_booking.queue_status = 'inService' THEN
        RAISE EXCEPTION 'Booking cannot be cancelled once service is in progress.';
    ELSIF v_booking.queue_status = 'completed' THEN
        RAISE EXCEPTION 'Booking cannot be cancelled once service is completed.';
    END IF;

    -- Server-Authoritative Fee Calculation:
    -- If confirmed by shop: ₹2 (200 paise) cancellation fee recorded under policy
    -- If pending: ₹0 fee
    IF v_booking.booking_status = 'confirmed' THEN
        v_cancel_fee := 200;
        v_fee_eligible := true;
    ELSE
        v_cancel_fee := 0;
        v_fee_eligible := false;
    END IF;

    -- Atomically update booking with conditional lifecycle guard
    UPDATE public.bookings
    SET
        booking_status = 'cancelled',
        queue_status = 'cancelled',
        cancelled_by = 'customer',
        cancellation_reason = p_reason,
        cancellation_fee_paise = v_cancel_fee,
        cancellation_fee_eligible = v_fee_eligible,
        platform_fee_paise = 0, -- Cancelled bookings strictly incur ₹0 platform completion fee
        updated_at = now()
    WHERE id = p_booking_id
      AND booking_status IN ('pending', 'confirmed')
      AND queue_status NOT IN ('inService', 'completed')
    RETURNING * INTO v_updated_booking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot be cancelled because its status has changed.', p_booking_id;
    END IF;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking),
        'items', COALESCE(
            (SELECT jsonb_agg(to_jsonb(bsi))
             FROM public.booking_service_items bsi
             WHERE bsi.booking_id = v_updated_booking.id),
            '[]'::jsonb
        )
    ) INTO v_result;

    RETURN v_result;
END;
$$;

-- 6. SECURE SERVER-SIDE SHOP OWNER CANCELLATION RPC (CONCURRENCY-SAFE)
CREATE OR REPLACE FUNCTION public.cancel_shop_booking(
    p_booking_id TEXT,
    p_reason TEXT DEFAULT 'Shop owner cancelled slot'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    v_caller_id UUID;
    v_booking RECORD;
    v_shop RECORD;
    v_updated_booking RECORD;
    v_result JSONB;
BEGIN
    v_caller_id := (SELECT auth.uid());
    IF v_caller_id IS NULL THEN
        RAISE EXCEPTION 'Authentication required.';
    END IF;

    -- Concurrency row lock: Prevent race conditions with concurrent cancellations or status updates
    SELECT * INTO v_booking
    FROM public.bookings
    WHERE id = p_booking_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % not found.', p_booking_id;
    END IF;

    -- Check shop ownership: Caller must own the shop for this booking
    SELECT * INTO v_shop FROM public.shops
    WHERE id = v_booking.shop_id AND owner_id IS NOT NULL AND owner_id = v_caller_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Unauthorized: You do not own the shop for this booking.';
    END IF;

    -- Idempotent check: If already cancelled, return existing state without duplicate mutation
    IF v_booking.booking_status = 'cancelled' THEN
        SELECT jsonb_build_object(
            'booking', to_jsonb(v_booking),
            'items', COALESCE(
                (SELECT jsonb_agg(to_jsonb(bsi))
                 FROM public.booking_service_items bsi
                 WHERE bsi.booking_id = v_booking.id),
                '[]'::jsonb
            )
        ) INTO v_result;
        RETURN v_result;
    END IF;

    -- Lifecycle guard: Shop owner cannot cancel an already completed booking
    IF v_booking.booking_status NOT IN ('pending', 'confirmed') THEN
        RAISE EXCEPTION 'Booking in status % cannot be cancelled.', v_booking.booking_status;
    END IF;

    -- Shop initiated cancellation incurs ₹0 customer cancellation fee and ₹0 platform fee
    UPDATE public.bookings
    SET
        booking_status = 'cancelled',
        queue_status = 'cancelled',
        cancelled_by = 'shopOwner',
        cancellation_reason = p_reason,
        cancellation_fee_paise = 0,
        cancellation_fee_eligible = false,
        platform_fee_paise = 0,
        updated_at = now()
    WHERE id = p_booking_id AND booking_status IN ('pending', 'confirmed')
    RETURNING * INTO v_updated_booking;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking % cannot be cancelled because its status has changed.', p_booking_id;
    END IF;

    SELECT jsonb_build_object(
        'booking', to_jsonb(v_updated_booking),
        'items', COALESCE(
            (SELECT jsonb_agg(to_jsonb(bsi))
             FROM public.booking_service_items bsi
             WHERE bsi.booking_id = v_updated_booking.id),
            '[]'::jsonb
        )
    ) INTO v_result;
    RETURN v_result;
END;
$$;

-- 7. FUNCTION PERMISSION GRANTS (EXPLICIT FUNCTION SIGNATURES)
REVOKE ALL ON FUNCTION public.create_customer_booking(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TIMESTAMPTZ, TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_customer_booking(TEXT, TEXT) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.cancel_shop_booking(TEXT, TEXT) FROM PUBLIC, anon;

GRANT EXECUTE ON FUNCTION public.create_customer_booking(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, JSONB, TIMESTAMPTZ, TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_customer_booking(TEXT, TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION public.cancel_shop_booking(TEXT, TEXT) TO authenticated;

-- 8. COMPREHENSIVE MVP CATALOG SEEDING (HAIR & SKIN, CLOTHING, AUTO CARE)
-- Note: All seeded shops have owner_id NULL by default (unclaimed demo records).
-- Production shop onboarding requires assigning a verified auth.users(id) to owner_id.
-- Protected by ON CONFLICT (id) DO NOTHING so existing production records and owner-customized
-- prices/durations are NEVER overwritten during migration reruns.

INSERT INTO public.shops (id, name, address, rating)
VALUES
    -- Hair & Skin
    ('urban_gents_barber', 'Urban Gents Barber', '100ft Road, Indiranagar • 1.2 km', '4.8'),
    ('glow_and_go_salon', 'Glow & Go Salon', '12th Main Road, Indiranagar • 2.5 km', '4.9'),
    ('radiance_beauty_parlour', 'Radiance Beauty Parlour', 'CMH Road, Indiranagar • 3.1 km', '4.7'),
    ('glamour_lounge', 'Glamour Lounge', 'Indiranagar, Bangalore', '4.8'),

    -- Clothing
    ('elegance_boutique', 'Elegance Boutique', 'Defense Colony, Indiranagar • 1.5 km', '4.8'),
    ('express_dry_cleaners', 'Express Dry Cleaners', 'Double Road, Indiranagar • 2.0 km', '4.6'),

    -- Auto Care
    ('speedy_auto_care', 'Speedy Auto Care', 'Ring Road, Indiranagar • 1.8 km', '4.8'),
    ('apex_motor_works', 'Apex Motor Works', 'Old Airport Road • 3.4 km', '4.9')
ON CONFLICT (id) DO NOTHING;

-- Authoritative Services for all Active MVP Shops (Deterministic Canonical IDs + Legacy Aliases)
-- Protected by ON CONFLICT (id) DO NOTHING so owner-customized prices are strictly preserved.
INSERT INTO public.services (id, shop_id, name, category, price_paise, duration_minutes, description)
VALUES
    -- =========================================================================
    -- HAIR & SKIN: Urban Gents Barber (Canonical + Aliases)
    -- =========================================================================
    ('srv_urban_gents_barber_men_s_haircut', 'urban_gents_barber', 'Men''s Haircut', 'Barber', 20000, 30, 'Classic scissor and clipper haircut'),
    ('srv_urban_gents_barber_beard_trim', 'urban_gents_barber', 'Beard Trim', 'Barber', 15000, 20, 'Precision beard shaping and trim'),
    ('srv_urban_gents_barber_haircut_and_beard', 'urban_gents_barber', 'Haircut & Beard', 'Barber', 35000, 45, 'Full hair cut and beard sculpt combo'),
    ('srv_urban_gents_barber_shaving', 'urban_gents_barber', 'Shaving', 'Barber', 12000, 20, 'Hot towel classic razor shave'),
    ('srv_urban_gents_barber_hair_styling', 'urban_gents_barber', 'Hair Styling', 'Barber', 18000, 20, 'Premium pomade blow-dry and styling'),
    ('srv_ugb_haircut', 'urban_gents_barber', 'Men''s Haircut', 'Barber', 20000, 30, 'Classic scissor and clipper haircut'),
    ('srv_ugb_beard', 'urban_gents_barber', 'Beard Trim', 'Barber', 15000, 20, 'Precision beard shaping and trim'),
    ('srv_haircut', 'urban_gents_barber', 'Haircut', 'Barber', 35000, 30, 'Precision fade & styling'),
    ('srv_beard', 'urban_gents_barber', 'Beard Sculpting', 'Barber', 30000, 20, 'Beard trim and shape'),

    -- =========================================================================
    -- HAIR & SKIN: Glow & Go Salon (Canonical)
    -- =========================================================================
    ('srv_glow_and_go_salon_haircut_and_styling', 'glow_and_go_salon', 'Haircut & Styling', 'Salon', 45000, 40, 'Modern cut, wash, and blow dry'),
    ('srv_glow_and_go_salon_hair_wash', 'glow_and_go_salon', 'Hair Wash', 'Salon', 30000, 25, 'Standard cleanse and conditioning'),
    ('srv_glow_and_go_salon_hair_colour', 'glow_and_go_salon', 'Hair Colour', 'Salon', 120000, 60, 'Global colour or root touch-up'),
    ('srv_glow_and_go_salon_hair_spa', 'glow_and_go_salon', 'Hair Spa', 'Salon', 80000, 45, 'Deep nourishing scalp massage and mask'),
    ('srv_glow_and_go_salon_facial', 'glow_and_go_salon', 'Facial', 'Salon', 85000, 50, 'Radiance brightening facial'),
    ('srv_glow_and_go_salon_hair_treatment', 'glow_and_go_salon', 'Hair Treatment', 'Salon', 180000, 75, 'Keratin or botox protein treatment'),

    -- =========================================================================
    -- HAIR & SKIN: Radiance Beauty Parlour (Canonical)
    -- =========================================================================
    ('srv_radiance_beauty_parlour_threading', 'radiance_beauty_parlour', 'Threading', 'Beauty Parlour', 8000, 15, 'Eyebrow and upper lip threading'),
    ('srv_radiance_beauty_parlour_waxing', 'radiance_beauty_parlour', 'Waxing', 'Beauty Parlour', 60000, 40, 'Full arms and legs honey waxing'),
    ('srv_radiance_beauty_parlour_manicure', 'radiance_beauty_parlour', 'Manicure', 'Beauty Parlour', 40000, 30, 'Classic nail shaping and cuticle care'),
    ('srv_radiance_beauty_parlour_pedicure', 'radiance_beauty_parlour', 'Pedicure', 'Beauty Parlour', 50000, 40, 'Relaxing foot soak and scrub'),
    ('srv_radiance_beauty_parlour_makeup', 'radiance_beauty_parlour', 'Makeup', 'Beauty Parlour', 150000, 60, 'Party wear radiant makeup'),
    ('srv_radiance_beauty_parlour_facial', 'radiance_beauty_parlour', 'Facial', 'Beauty Parlour', 75000, 45, 'Herbal glow and facial treatment'),

    -- =========================================================================
    -- HAIR & SKIN: Glamour Lounge (Canonical + Aliases)
    -- =========================================================================
    ('srv_glamour_lounge_hair_wash', 'glamour_lounge', 'Hair Wash', 'Salon', 30000, 25, 'Standard wash and conditioning'),
    ('srv_glamour_lounge_hair_spa', 'glamour_lounge', 'Hair Spa', 'Salon', 70000, 45, 'Deep conditioning treatment'),
    ('srv_glamour_lounge_facial', 'glamour_lounge', 'Facial', 'Salon', 80000, 40, 'Rejuvenating herbal facial'),
    ('s1', 'glamour_lounge', 'Hair Wash', 'Salon', 30000, 25, 'Standard wash and conditioning'),
    ('s2', 'glamour_lounge', 'Hair Spa', 'Salon', 70000, 45, 'Deep conditioning treatment'),
    ('s3', 'glamour_lounge', 'Facial', 'Salon', 80000, 40, 'Rejuvenating herbal facial'),

    -- =========================================================================
    -- CLOTHING: Elegance Boutique (Canonical)
    -- =========================================================================
    ('srv_elegance_boutique_alterations', 'elegance_boutique', 'Alterations', 'Boutique', 25000, 30, 'Hemming and seam fitting adjustments'),
    ('srv_elegance_boutique_custom_stitching', 'elegance_boutique', 'Custom Stitching', 'Boutique', 150000, 1440, 'Bespoke suit or dress tailoring'),
    ('srv_elegance_boutique_blouse_stitching', 'elegance_boutique', 'Blouse Stitching', 'Boutique', 65000, 720, 'Designer blouse stitching and piping'),
    ('srv_elegance_boutique_fitting_appointment', 'elegance_boutique', 'Fitting Appointment', 'Boutique', 40000, 45, 'Trial room master tailor fitting'),
    ('srv_elegance_boutique_consultation', 'elegance_boutique', 'Consultation', 'Boutique', 50000, 45, 'Wardrobe and style consultation'),

    -- =========================================================================
    -- CLOTHING: Express Dry Cleaners (Canonical)
    -- =========================================================================
    ('srv_express_dry_cleaners_dry_cleaning', 'express_dry_cleaners', 'Dry Cleaning', 'Dry Cleaner', 22000, 1440, 'Solvent gentle cleaning for formals'),
    ('srv_express_dry_cleaners_steam_ironing', 'express_dry_cleaners', 'Steam Ironing', 'Dry Cleaner', 8000, 120, 'Crease-free commercial steam press'),
    ('srv_express_dry_cleaners_wash_and_iron', 'express_dry_cleaners', 'Wash & Iron', 'Dry Cleaner', 15000, 1440, 'Daily wear wash, tumble and press'),
    ('srv_express_dry_cleaners_express_cleaning', 'express_dry_cleaners', 'Express Cleaning', 'Dry Cleaner', 35000, 240, 'Same-day turnaround 4-hour priority'),
    ('srv_express_dry_cleaners_delicate_garment_care', 'express_dry_cleaners', 'Delicate Garment Care', 'Dry Cleaner', 45000, 2880, 'Silk, zari and bridal preservation'),

    -- =========================================================================
    -- AUTO CARE: Speedy Auto Care (Canonical)
    -- =========================================================================
    ('srv_speedy_auto_care_exterior_wash', 'speedy_auto_care', 'Exterior Wash', 'Car & Bike Washing', 25000, 20, 'High pressure jet wash and wheel rinse'),
    ('srv_speedy_auto_care_basic_wash', 'speedy_auto_care', 'Basic Wash', 'Car & Bike Washing', 25000, 20, 'Body wash and windshield clean'),
    ('srv_speedy_auto_care_foam_wash', 'speedy_auto_care', 'Foam Wash', 'Car & Bike Washing', 35000, 30, 'Snow foam pre-soak and gloss shampoo'),
    ('srv_speedy_auto_care_wash_vacuum', 'speedy_auto_care', 'Wash + Vacuum', 'Car & Bike Washing', 45000, 40, 'Foam wash and full interior vacuum'),
    ('srv_speedy_auto_care_interior_cleaning', 'speedy_auto_care', 'Interior Cleaning', 'Car & Bike Washing', 70000, 50, 'Dashboard deep polish and upholstery clean'),
    ('srv_speedy_auto_care_full_detailing', 'speedy_auto_care', 'Full Detailing', 'Car & Bike Washing', 120000, 75, 'Clay bar, machine polish and interior shampoo'),
    ('srv_speedy_auto_care_oil_change', 'speedy_auto_care', 'Oil Change', 'Car & Bike Servicing', 65000, 30, 'Synthetic oil drain, refill and filter check'),
    ('srv_speedy_auto_care_full_vehicle_service', 'speedy_auto_care', 'Full Vehicle Service', 'Car & Bike Servicing', 180000, 90, 'Comprehensive fluid, plug and brake tuneup'),
    ('srv_speedy_auto_care_puncture_repair', 'speedy_auto_care', 'Puncture Repair', 'Car & Bike Repairing', 30000, 25, 'Tubeless tyre puncture repair and pressure fill'),

    -- =========================================================================
    -- AUTO CARE: Apex Motor Works (Canonical)
    -- =========================================================================
    ('srv_apex_motor_works_ac_service', 'apex_motor_works', 'AC Service', 'Car & Bike Servicing', 95000, 45, 'Coolant gas top-up and filter decontamination'),
    ('srv_apex_motor_works_brake_inspection', 'apex_motor_works', 'Brake Inspection', 'Car & Bike Servicing', 40000, 30, 'Pad wear, rotor disc and brake fluid check'),
    ('srv_apex_motor_works_general_inspection', 'apex_motor_works', 'General Inspection', 'Car & Bike Servicing', 50000, 40, '40-point safety and electronic checkup'),
    ('srv_apex_motor_works_engine_diagnostics', 'apex_motor_works', 'Engine Diagnostics', 'Car & Bike Repairing', 50000, 30, 'OBD2 scanner check and error clearing'),
    ('srv_apex_motor_works_brake_repair', 'apex_motor_works', 'Brake Repair', 'Car & Bike Repairing', 75000, 45, 'Pad replacement and hydraulic bleeding'),
    ('srv_apex_motor_works_battery_and_electrical_check', 'apex_motor_works', 'Battery & Electrical Check', 'Car & Bike Repairing', 45000, 30, 'Alternator voltage and cold cranking test'),
    ('srv_apex_motor_works_general_repair_inspection', 'apex_motor_works', 'General Repair Inspection', 'Car & Bike Repairing', 40000, 30, 'Mechanical knocking and noise diagnostic'),
    ('srv_apex_motor_works_custom_wrap', 'apex_motor_works', 'Custom Wrap', 'Car & Bike Modification', 450000, 1440, 'Vinyl body wrap consultation and booking'),
    ('srv_apex_motor_works_styling_consultation', 'apex_motor_works', 'Styling Consultation', 'Car & Bike Modification', 50000, 45, 'Body kit and aesthetic modification review'),
    ('srv_apex_motor_works_accessories_installation', 'apex_motor_works', 'Accessories Installation', 'Car & Bike Modification', 120000, 60, 'Lighting, dashcam and audio install bay'),
    ('srv_apex_motor_works_performance_upgrade_consultation', 'apex_motor_works', 'Performance Upgrade Consultation', 'Car & Bike Modification', 150000, 60, 'Exhaust and suspension tuning advisory'),
    ('srv_apex_motor_works_custom_modification_consultation', 'apex_motor_works', 'Custom Modification Consultation', 'Car & Bike Modification', 100000, 60, 'Full fabrication project consultation')
ON CONFLICT (id) DO NOTHING;
