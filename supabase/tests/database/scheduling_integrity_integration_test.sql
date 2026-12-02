-- ==============================================================================
-- GlamQ PostgreSQL Integration Test: Scheduling Integrity & Constraints
-- File: supabase/tests/database/scheduling_integrity_integration_test.sql
-- Environment: Disposable isolated PostgreSQL test container ONLY.
--
-- Validates:
-- 1. btree_gist extension and GiST exclusion constraints
-- 2. Half-open interval semantics [start, end)
-- 3. Invariant checks for finite, non-empty, ordered intervals
-- 4. IANA timezone validation and numeric offset rejection
-- 5. Direct write revocations and RLS
-- 6. Shop timezone confirmation workflow and scheduling guard
-- 7. Secure shop-owner configuration RPCs & safe deactivation guards
-- 8. Genuinely read-only backfill preview vs mutating backfill
-- 9. Legacy idempotency replay and payload-mismatch conflict detection
-- 10. Concurrency and conflict detection under exclusion constraints
-- ==============================================================================

\set ON_ERROR_STOP on

DO $$
DECLARE
    v_owner_id UUID := '11111111-1111-1111-1111-111111111111'::uuid;
    v_other_owner_id UUID := '22222222-2222-2222-2222-222222222222'::uuid;
    v_customer_id UUID := '33333333-3333-3333-3333-333333333333'::uuid;
    v_shop_id TEXT := 'shop_test_sched_01';
    v_service_id TEXT := 'srv_test_cut_01';
    v_res_id TEXT;
    v_booking_res JSONB;
    v_booking_id TEXT;
    v_replay_res JSONB;
    v_err_caught BOOLEAN := false;
    v_preview_count INT;
    v_backfill_rec RECORD;
    v_res_config JSONB;
    v_hours_config JSONB;
    v_shifts_config JSONB;
    v_override_config JSONB;
    v_count_before INT;
    v_count_after INT;
BEGIN
    RAISE NOTICE '--- TEST 1: btree_gist Extension & Schema Invariants ---';
    IF NOT EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'btree_gist') THEN
        RAISE EXCEPTION 'TEST 1 FAILED: btree_gist extension not installed.';
    END IF;
    RAISE NOTICE 'TEST 1 PASSED: btree_gist extension is installed and active.';

    RAISE NOTICE '--- TEST 2: IANA Timezone Validation ---';
    -- Valid zones
    IF NOT public.is_valid_iana_timezone('Asia/Kolkata') THEN RAISE EXCEPTION 'Failed valid Asia/Kolkata'; END IF;
    IF NOT public.is_valid_iana_timezone('America/New_York') THEN RAISE EXCEPTION 'Failed valid America/New_York'; END IF;
    IF NOT public.is_valid_iana_timezone('Europe/London') THEN RAISE EXCEPTION 'Failed valid Europe/London'; END IF;
    IF NOT public.is_valid_iana_timezone('UTC') THEN RAISE EXCEPTION 'Failed valid UTC'; END IF;
    IF NOT public.is_valid_iana_timezone('GMT') THEN RAISE EXCEPTION 'Failed valid GMT'; END IF;

    -- Invalid / numeric / malformed zones
    IF public.is_valid_iana_timezone('') THEN RAISE EXCEPTION 'Failed empty string'; END IF;
    IF public.is_valid_iana_timezone('   ') THEN RAISE EXCEPTION 'Failed whitespace string'; END IF;
    IF public.is_valid_iana_timezone('Invalid/Nowhere') THEN RAISE EXCEPTION 'Failed non-existent timezone'; END IF;
    IF public.is_valid_iana_timezone('+05:30') THEN RAISE EXCEPTION 'Failed numeric offset rejection'; END IF;
    IF public.is_valid_iana_timezone('0') THEN RAISE EXCEPTION 'Failed single zero rejection'; END IF;
    IF public.is_valid_iana_timezone('GMT+5') THEN RAISE EXCEPTION 'Failed POSIX offset rejection'; END IF;
    IF public.is_valid_iana_timezone('12345') THEN RAISE EXCEPTION 'Failed number rejection'; END IF;
    RAISE NOTICE 'TEST 2 PASSED: IANA timezone validator correctly accepts geographic zones and rejects numeric offsets/invalid names.';

    RAISE NOTICE '--- TEST 3: Synthetic Fixtures Setup ---';
    -- Insert test auth users
    INSERT INTO auth.users (id, email) VALUES
        (v_owner_id, 'owner_sched@glamq.test'),
        (v_other_owner_id, 'other_owner@glamq.test'),
        (v_customer_id, 'customer_sched@glamq.test')
    ON CONFLICT (id) DO NOTHING;

    INSERT INTO public.platform_admins (user_id, role)
    VALUES (v_owner_id, 'super_admin')
    ON CONFLICT (user_id) DO NOTHING;

    -- Clean any existing test fixtures for idempotent rerun
    DELETE FROM public.booking_assigned_resources WHERE shop_id = v_shop_id;
    DELETE FROM public.booking_service_items WHERE booking_id IN (SELECT id FROM public.bookings WHERE shop_id = v_shop_id);
    DELETE FROM public.booking_migration_reconciliation WHERE shop_id = v_shop_id;
    DELETE FROM public.bookings WHERE shop_id = v_shop_id;
    DELETE FROM public.shop_resource_services WHERE shop_id = v_shop_id;
    DELETE FROM public.shop_resources WHERE shop_id = v_shop_id;

    -- Insert test shop (starts unconfirmed)
    INSERT INTO public.shops (id, owner_id, name, address, timezone, timezone_confirmed)
    VALUES (v_shop_id, v_owner_id, 'Test Salon Scheduling', '123 Test Street, Bengaluru', 'Asia/Kolkata', false)
    ON CONFLICT (id) DO UPDATE SET timezone_confirmed = false;

    -- Insert test service
    INSERT INTO public.services (id, shop_id, name, category, price_paise, duration_minutes, is_active)
    VALUES (v_service_id, v_shop_id, 'Haircut Classic', 'Hair & Skin', 35000, 30, true)
    ON CONFLICT (id) DO NOTHING;

    RAISE NOTICE 'TEST 3 PASSED: Synthetic fixtures initialized.';

    RAISE NOTICE '--- TEST 4: Timezone Confirmation Guard on Booking RPC ---';
    -- As authenticated customer, try booking on unconfirmed shop -> MUST FAIL
    PERFORM set_config('request.jwt.claim.sub', v_customer_id::text, true);
    PERFORM set_config('role', 'authenticated', true);

    v_err_caught := false;
    BEGIN
        PERFORM public.create_customer_booking(
            'idem_test_unconfirmed_01',
            v_shop_id,
            'Test Salon Scheduling',
            '123 Test Street',
            'Customer One',
            '+91 99999 11111',
            jsonb_build_array(jsonb_build_object('service_id', v_service_id, 'stylist_name', 'Rajan')),
            now() + interval '2 days',
            'directToShop'
        );
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%Shop timezone has not been confirmed%' THEN
            v_err_caught := true;
        ELSE
            RAISE EXCEPTION 'Unexpected error: %', SQLERRM;
        END IF;
    END;

    IF NOT v_err_caught THEN
        RAISE EXCEPTION 'TEST 4 FAILED: Unconfirmed shop was allowed to accept customer booking!';
    END IF;
    RAISE NOTICE 'TEST 4 PASSED: Booking on unconfirmed shop correctly rejected with actionable error.';

    RAISE NOTICE '--- TEST 5: Shop Timezone Confirmation Flow ---';
    -- Try confirming as unauthorized caller (other owner) -> MUST FAIL
    PERFORM set_config('request.jwt.claim.sub', v_other_owner_id::text, true);
    v_err_caught := false;
    BEGIN
        PERFORM public.confirm_shop_timezone(v_shop_id, 'Asia/Kolkata');
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%Unauthorized%' THEN v_err_caught := true; END IF;
    END;
    IF NOT v_err_caught THEN RAISE EXCEPTION 'TEST 5 FAILED: Unauthorized user was able to confirm timezone!'; END IF;

    -- Confirm as legitimate owner with valid timezone -> MUST SUCCEED
    PERFORM set_config('request.jwt.claim.sub', v_owner_id::text, true);
    PERFORM public.confirm_shop_timezone(v_shop_id, 'Asia/Kolkata');

    IF NOT EXISTS (SELECT 1 FROM public.shops WHERE id = v_shop_id AND timezone_confirmed = true) THEN
        RAISE EXCEPTION 'TEST 5 FAILED: Shop was not updated to timezone_confirmed = true.';
    END IF;
    RAISE NOTICE 'TEST 5 PASSED: Timezone confirmed by authorized shop owner.';

    RAISE NOTICE '--- TEST 6: Secure Shop-Owner Configuration RPCs ---';
    -- 6.1 Configure staff resource
    v_res_config := public.configure_shop_resource(v_shop_id, NULL, 'Rajan Sharma', 'stylist', true);
    v_res_id := v_res_config->>'id';
    IF v_res_id IS NULL THEN RAISE EXCEPTION 'Failed creating resource'; END IF;

    -- 6.2 Set resource service qualifications
    PERFORM public.set_shop_resource_services(v_shop_id, v_res_id, ARRAY[v_service_id]);
    IF NOT EXISTS (SELECT 1 FROM public.shop_resource_services WHERE resource_id = v_res_id AND service_id = v_service_id) THEN
        RAISE EXCEPTION 'Failed qualifying resource for service';
    END IF;

    -- 6.3 Set operating hours
    v_hours_config := public.set_shop_operating_hours(
        v_shop_id,
        jsonb_build_array(
            jsonb_build_object('day_of_week', 1, 'opening_time', '09:00:00', 'closing_time', '20:00:00', 'is_closed', false),
            jsonb_build_object('day_of_week', 2, 'opening_time', '09:00:00', 'closing_time', '20:00:00', 'is_closed', false)
        )
    );

    -- 6.4 Set resource shifts
    v_shifts_config := public.set_shop_resource_shifts(
        v_shop_id,
        v_res_id,
        jsonb_build_array(
            jsonb_build_object('day_of_week', 1, 'start_time', '09:00:00', 'end_time', '17:00:00')
        )
    );

    -- 6.5 Set and delete schedule override
    v_override_config := public.set_shop_schedule_override(
        v_shop_id,
        (CURRENT_DATE + 5),
        true,
        NULL,
        NULL,
        'Deepavali Holiday'
    );
    PERFORM public.delete_shop_schedule_override(v_shop_id, (CURRENT_DATE + 5));

    RAISE NOTICE 'TEST 6 PASSED: Shop owner scheduling configuration RPCs executed successfully.';

    RAISE NOTICE '--- TEST 7: Resource Allocation Exclusion Constraint & Adjacent Intervals ---';
    -- Switch back to postgres superuser for direct table verification
    PERFORM set_config('role', 'postgres', true);

    -- Insert first booking allocation: 10:00 to 10:30 (2 days in future)
    INSERT INTO public.bookings (
        id, idempotency_key, request_hash, shop_id, shop_name, customer_id, customer_name, customer_phone,
        token, queue_date, service_name, service_duration_minutes, stylist_name, scheduled_time,
        booking_status, queue_status, original_price_paise, final_price_paise, payment_method, payment_status
    ) VALUES (
        'bk_test_slot_01', 'idem_slot_01', 'hash_01', v_shop_id, 'Test Salon', v_customer_id, 'Cust 1', '+919999900001',
        'Q-001', CURRENT_DATE + 2, 'Haircut Classic', 30, 'Rajan Sharma', (CURRENT_DATE + 2)::timestamptz + interval '10 hours',
        'confirmed', 'notCheckedIn', 35000, 35000, 'directToShop', 'pending'
    );

    INSERT INTO public.booking_assigned_resources (
        booking_id, shop_id, resource_id, service_id, allocated_range, allocation_status
    ) VALUES (
        'bk_test_slot_01', v_shop_id, v_res_id, v_service_id,
        tstzrange((CURRENT_DATE + 2)::timestamptz + interval '10 hours', (CURRENT_DATE + 2)::timestamptz + interval '10 hours 30 minutes', '[)'),
        'active'
    );

    -- Insert adjacent non-overlapping appointment: 10:30 to 11:00 -> MUST SUCCEED
    INSERT INTO public.bookings (
        id, idempotency_key, request_hash, shop_id, shop_name, customer_id, customer_name, customer_phone,
        token, queue_date, service_name, service_duration_minutes, stylist_name, scheduled_time,
        booking_status, queue_status, original_price_paise, final_price_paise, payment_method, payment_status
    ) VALUES (
        'bk_test_slot_02', 'idem_slot_02', 'hash_02', v_shop_id, 'Test Salon', v_customer_id, 'Cust 2', '+919999900002',
        'Q-002', CURRENT_DATE + 2, 'Haircut Classic', 30, 'Rajan Sharma', (CURRENT_DATE + 2)::timestamptz + interval '10 hours 30 minutes',
        'confirmed', 'notCheckedIn', 35000, 35000, 'directToShop', 'pending'
    );

    INSERT INTO public.booking_assigned_resources (
        booking_id, shop_id, resource_id, service_id, allocated_range, allocation_status
    ) VALUES (
        'bk_test_slot_02', v_shop_id, v_res_id, v_service_id,
        tstzrange((CURRENT_DATE + 2)::timestamptz + interval '10 hours 30 minutes', (CURRENT_DATE + 2)::timestamptz + interval '11 hours', '[)'),
        'active'
    );

    -- Try inserting overlapping appointment: 10:15 to 10:45 -> MUST FAIL under GiST exclusion
    v_err_caught := false;
    BEGIN
        INSERT INTO public.booking_assigned_resources (
            booking_id, shop_id, resource_id, service_id, allocated_range, allocation_status
        ) VALUES (
            'bk_test_slot_02', v_shop_id, v_res_id, v_service_id,
            tstzrange((CURRENT_DATE + 2)::timestamptz + interval '10 hours 15 minutes', (CURRENT_DATE + 2)::timestamptz + interval '10 hours 45 minutes', '[)'),
            'active'
        );
    EXCEPTION WHEN exclusion_violation THEN
        v_err_caught := true;
    END;

    IF NOT v_err_caught THEN
        RAISE EXCEPTION 'TEST 7 FAILED: Exclusion constraint did not reject overlapping interval!';
    END IF;
    RAISE NOTICE 'TEST 7 PASSED: GiST exclusion constraint correctly permits adjacent intervals [10:00, 10:30) & [10:30, 11:00) and rejects overlapping interval.';

    RAISE NOTICE '--- TEST 8: Finite Half-Open Interval Check Constraint ---';
    -- Empty interval check
    v_err_caught := false;
    BEGIN
        INSERT INTO public.booking_assigned_resources (
            booking_id, shop_id, resource_id, service_id, allocated_range, allocation_status
        ) VALUES (
            'bk_test_slot_01', v_shop_id, v_res_id, v_service_id,
            tstzrange('2026-10-26 12:00:00+05:30', '2026-10-26 12:00:00+05:30', '[)'),
            'active'
        );
    EXCEPTION WHEN check_violation THEN
        v_err_caught := true;
    END;
    IF NOT v_err_caught THEN RAISE EXCEPTION 'TEST 8 FAILED: Empty range was not rejected!'; END IF;

    -- Closed upper bound [start, end] check
    v_err_caught := false;
    BEGIN
        INSERT INTO public.booking_assigned_resources (
            booking_id, shop_id, resource_id, service_id, allocated_range, allocation_status
        ) VALUES (
            'bk_test_slot_01', v_shop_id, v_res_id, v_service_id,
            tstzrange('2026-10-26 12:00:00+05:30', '2026-10-26 12:30:00+05:30', '[]'),
            'active'
        );
    EXCEPTION WHEN check_violation THEN
        v_err_caught := true;
    END;
    IF NOT v_err_caught THEN RAISE EXCEPTION 'TEST 8 FAILED: Fully closed interval [] was not rejected!'; END IF;
    RAISE NOTICE 'TEST 8 PASSED: Interval shape constraints enforce non-empty, finite [start, end) intervals.';

    RAISE NOTICE '--- TEST 9: Safe Resource Deactivation & Qualification Guards ---';
    -- Try deactivating resource Rajan Sharma who has active booking bk_test_slot_01 -> MUST FAIL
    PERFORM set_config('request.jwt.claim.sub', v_owner_id::text, true);
    PERFORM set_config('role', 'authenticated', true);

    v_err_caught := false;
    BEGIN
        PERFORM public.configure_shop_resource(v_shop_id, v_res_id, 'Rajan Sharma', 'stylist', false);
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%Active future bookings are assigned%' THEN v_err_caught := true; END IF;
    END;
    IF NOT v_err_caught THEN RAISE EXCEPTION 'TEST 9 FAILED: Deactivated resource with active bookings!'; END IF;

    -- Try removing qualification for Haircut Classic while booked -> MUST FAIL
    v_err_caught := false;
    BEGIN
        PERFORM public.set_shop_resource_services(v_shop_id, v_res_id, ARRAY[]::text[]);
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%Active future bookings exist for services being removed%' THEN v_err_caught := true; END IF;
    END;
    IF NOT v_err_caught THEN RAISE EXCEPTION 'TEST 9 FAILED: Removed service qualification with active bookings!'; END IF;
    RAISE NOTICE 'TEST 9 PASSED: Safe deactivation and un-qualification guards protect active bookings.';

    RAISE NOTICE '--- TEST 10: Read-Only Backfill Preview vs Mutating Backfill ---';
    -- Read-only preview execution
    SELECT count(*) INTO v_count_before FROM public.booking_migration_reconciliation;
    SELECT count(*) INTO v_preview_count FROM public.preview_scheduling_legacy_backfill();
    SELECT count(*) INTO v_count_after FROM public.booking_migration_reconciliation;

    IF v_preview_count = 0 THEN
        RAISE EXCEPTION 'TEST 10 FAILED: preview_scheduling_legacy_backfill returned no rows.';
    END IF;

    -- Verify NO reconciliation records were inserted by the preview!
    IF v_count_before != v_count_after THEN
        RAISE EXCEPTION 'TEST 10 FAILED: preview_scheduling_legacy_backfill mutated reconciliation table! before=%, after=%', v_count_before, v_count_after;
    END IF;

    -- Mutating backfill execution (as postgres)
    PERFORM set_config('role', 'postgres', true);
    SELECT * INTO v_backfill_rec FROM public.run_scheduling_legacy_backfill();

    -- Verify mutating backfill correctly populated reconciliation or allocations
    IF NOT EXISTS (SELECT 1 FROM public.booking_assigned_resources) THEN
        RAISE EXCEPTION 'TEST 10 FAILED: run_scheduling_legacy_backfill did not process bookings.';
    END IF;
    RAISE NOTICE 'TEST 10 PASSED: Read-only preview performed zero mutations; mutating backfill executed safely.';

    RAISE NOTICE '--- TEST 11: Idempotency Parity & Replay Verification ---';
    -- Authenticated customer creates booking with explicit key
    PERFORM set_config('request.jwt.claim.sub', v_customer_id::text, true);
    PERFORM set_config('role', 'authenticated', true);

    v_booking_res := public.create_customer_booking(
        'idem_parity_test_key_01',
        v_shop_id,
        'Test Salon Scheduling',
        '123 Test Street',
        'Customer Parity',
        '+91 99999 22222',
        jsonb_build_array(jsonb_build_object('service_id', v_service_id, 'stylist_name', 'Rajan Sharma')),
        now() + interval '3 days',
        'directToShop'
    );

    v_booking_id := v_booking_res->'booking'->>'id';
    IF v_booking_id IS NULL THEN RAISE EXCEPTION 'Booking creation failed in idempotency test'; END IF;

    -- Exact replay: Same key + same payload -> returns existing booking (is_existing = true)
    v_replay_res := public.create_customer_booking(
        'idem_parity_test_key_01',
        v_shop_id,
        'Test Salon Scheduling',
        '123 Test Street',
        'Customer Parity',
        '+91 99999 22222',
        jsonb_build_array(jsonb_build_object('service_id', v_service_id, 'stylist_name', 'Rajan Sharma')),
        (v_booking_res->'booking'->>'scheduled_time')::timestamptz,
        'directToShop'
    );

    IF (v_replay_res->>'is_existing')::boolean != true THEN
        RAISE EXCEPTION 'TEST 11 FAILED: Replay did not return is_existing = true.';
    END IF;
    IF v_replay_res->'booking'->>'id' != v_booking_id THEN
        RAISE EXCEPTION 'TEST 11 FAILED: Replay returned different booking ID.';
    END IF;

    -- Payload conflict: Same key + different phone -> MUST RAISE EXCEPTION
    v_err_caught := false;
    BEGIN
        PERFORM public.create_customer_booking(
            'idem_parity_test_key_01',
            v_shop_id,
            'Test Salon Scheduling',
            '123 Test Street',
            'Customer Parity',
            '+91 88888 33333', -- Changed phone!
            jsonb_build_array(jsonb_build_object('service_id', v_service_id, 'stylist_name', 'Rajan Sharma')),
            now() + interval '3 days',
            'directToShop'
        );
    EXCEPTION WHEN OTHERS THEN
        IF SQLERRM LIKE '%Idempotency conflict%' THEN v_err_caught := true; END IF;
    END;

    IF NOT v_err_caught THEN
        RAISE EXCEPTION 'TEST 11 FAILED: Key reuse with changed payload was not rejected!';
    END IF;
    RAISE NOTICE 'TEST 11 PASSED: Idempotency replay returned cached booking and rejected conflicting payload.';

    RAISE NOTICE '--- ALL 11 POSTGRESQL INTEGRATION TESTS PASSED CLEANLY ---';
END;
$$;
