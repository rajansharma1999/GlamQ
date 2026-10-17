-- ==============================================================================
-- GlamQ Database Migration: Customer Multi-Service Booking Persistence (Schema Baseline)
-- Migration: 20261011000000_customer_booking_persistence.sql
-- Framework: Supabase (PostgreSQL 15+)
--
-- PURPOSE & ARCHITECTURAL DESIGN:
-- 1. Creates core relational tables: public.shops, public.services, public.bookings,
--    and public.booking_service_items.
-- 2. Establishes primary keys, foreign keys, check constraints, and performance indexes.
-- 3. Enables Row Level Security (RLS) on all tables.
--    NOTE: In accordance with security-by-default principles, public.bookings and
--    public.booking_service_items have RLS enabled with DEFAULT-DENY (no permissive
--    or unauthenticated policies are defined in this baseline).
-- 4. Authoritative policies, minimum privileges, and server-validated RPCs are
--    installed by migration 20261011000001_booking_security_hardening.sql.
-- ==============================================================================

-- 1. SHOPS TABLE
CREATE TABLE IF NOT EXISTS public.shops (
    id TEXT PRIMARY KEY,
    owner_id UUID REFERENCES auth.users(id),
    name TEXT NOT NULL,
    address TEXT NOT NULL,
    rating TEXT NOT NULL DEFAULT '4.8',
    interaction_model TEXT NOT NULL DEFAULT 'appointment_queue',
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 2. SERVICES TABLE (Authoritative catalog pricing and duration)
CREATE TABLE IF NOT EXISTS public.services (
    id TEXT PRIMARY KEY,
    shop_id TEXT NOT NULL REFERENCES public.shops(id) ON DELETE CASCADE,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    price_paise BIGINT NOT NULL CHECK (price_paise >= 0),
    duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0),
    description TEXT,
    is_active BOOLEAN NOT NULL DEFAULT true,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 3. BOOKINGS TABLE
CREATE TABLE IF NOT EXISTS public.bookings (
    id TEXT PRIMARY KEY,
    idempotency_key TEXT UNIQUE,
    shop_id TEXT NOT NULL REFERENCES public.shops(id),
    shop_name TEXT NOT NULL,
    shop_address TEXT,
    customer_id UUID REFERENCES auth.users(id),
    customer_name TEXT NOT NULL,
    customer_phone TEXT NOT NULL,
    token TEXT NOT NULL,
    service_name TEXT NOT NULL,
    service_duration_minutes INTEGER NOT NULL CHECK (service_duration_minutes > 0),
    stylist_name TEXT NOT NULL DEFAULT 'Assigned Stylist',
    scheduled_time TIMESTAMPTZ NOT NULL,
    booking_type TEXT NOT NULL DEFAULT 'appointment' CHECK (booking_type IN ('appointment', 'walkIn')),
    booking_status TEXT NOT NULL DEFAULT 'confirmed' CHECK (booking_status IN ('pending', 'confirmed', 'completed', 'cancelled')),
    queue_status TEXT NOT NULL DEFAULT 'notCheckedIn' CHECK (queue_status IN ('notCheckedIn', 'waiting', 'inService', 'completed', 'cancelled')),
    check_in_time TIMESTAMPTZ,
    service_start_time TIMESTAMPTZ,
    service_end_time TIMESTAMPTZ,
    original_price_paise BIGINT NOT NULL CHECK (original_price_paise >= 0),
    discount_paise BIGINT NOT NULL DEFAULT 0 CHECK (discount_paise >= 0),
    discount_funding TEXT NOT NULL DEFAULT 'none' CHECK (discount_funding IN ('none', 'shop', 'glamQ')),
    tax_basis_paise BIGINT NOT NULL DEFAULT 0,
    applicable_tax_paise BIGINT NOT NULL DEFAULT 0 CHECK (applicable_tax_paise >= 0),
    final_price_paise BIGINT NOT NULL CHECK (final_price_paise >= 0),
    payment_method TEXT NOT NULL DEFAULT 'directToShop' CHECK (payment_method IN ('directToShop', 'glamQCollected')),
    payment_status TEXT NOT NULL DEFAULT 'pending' CHECK (payment_status IN ('pending', 'collected', 'settled', 'refunded', 'partiallyRefunded')),
    collected_paise BIGINT NOT NULL DEFAULT 0,
    refund_paise BIGINT NOT NULL DEFAULT 0,
    cancellation_reason TEXT,
    cancelled_by TEXT NOT NULL DEFAULT 'none' CHECK (cancelled_by IN ('none', 'customer', 'shopOwner')),
    cancellation_fee_paise BIGINT NOT NULL DEFAULT 0,
    cancellation_fee_eligible BOOLEAN NOT NULL DEFAULT false,
    platform_fee_paise BIGINT NOT NULL DEFAULT 0,
    request_hash TEXT,
    queue_date DATE NOT NULL DEFAULT CURRENT_DATE,
    is_mock_data BOOLEAN NOT NULL DEFAULT false,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 4. BOOKING SERVICE ITEMS (Line-item historical snapshots)
CREATE TABLE IF NOT EXISTS public.booking_service_items (
    id TEXT PRIMARY KEY,
    booking_id TEXT NOT NULL REFERENCES public.bookings(id) ON DELETE CASCADE,
    service_id TEXT NOT NULL,
    service_name TEXT NOT NULL,
    price_paise BIGINT NOT NULL CHECK (price_paise >= 0),
    duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0),
    category TEXT,
    stylist_name TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- 5. PERFORMANCE AND INTEGRITY INDEXES
CREATE INDEX IF NOT EXISTS idx_bookings_shop_id ON public.bookings(shop_id);
CREATE INDEX IF NOT EXISTS idx_bookings_customer_phone ON public.bookings(customer_phone);
CREATE INDEX IF NOT EXISTS idx_bookings_customer_id ON public.bookings(customer_id);
CREATE INDEX IF NOT EXISTS idx_bookings_idempotency_key ON public.bookings(idempotency_key);
CREATE INDEX IF NOT EXISTS idx_bookings_scheduled_time ON public.bookings(scheduled_time);
CREATE INDEX IF NOT EXISTS idx_bookings_queue_date ON public.bookings(queue_date);
CREATE INDEX IF NOT EXISTS idx_bookings_booking_status ON public.bookings(booking_status);
CREATE UNIQUE INDEX IF NOT EXISTS uq_bookings_shop_queue_date_token ON public.bookings (shop_id, queue_date, token);
CREATE INDEX IF NOT EXISTS idx_booking_service_items_booking_id ON public.booking_service_items(booking_id);
CREATE INDEX IF NOT EXISTS idx_services_shop_id ON public.services(shop_id);

-- 6. ENABLE ROW LEVEL SECURITY (DEFAULT-DENY ON ALL TABLES)
ALTER TABLE public.shops ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.bookings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.booking_service_items ENABLE ROW LEVEL SECURITY;

-- 7. RLS POLICIES FOR SHOPS (Catalog discovery)
CREATE POLICY "Public read active shops"
    ON public.shops FOR SELECT
    USING (true);

CREATE POLICY "Shop owners manage own shop"
    ON public.shops FOR ALL
    USING (auth.uid() = owner_id);

-- 8. RLS POLICIES FOR SERVICES (Catalog discovery)
CREATE POLICY "Public read active services"
    ON public.services FOR SELECT
    USING (is_active = true);

CREATE POLICY "Shop owners manage own services"
    ON public.services FOR ALL
    USING (
        EXISTS (
            SELECT 1 FROM public.shops
            WHERE shops.id = services.shop_id AND shops.owner_id = auth.uid()
        )
    );

-- NOTE ON BOOKING POLICIES:
-- With RLS enabled and zero policies on public.bookings and public.booking_service_items,
-- all direct queries are strictly DENIED by PostgreSQL default-deny.
-- Secure authenticated-only access policies and server-authoritative RPCs are installed
-- by migration 20261011000001_booking_security_hardening.sql.

-- 9. SEED INITIAL SHOPS AND SERVICES (MVP HAIR & SKIN BASELINE)
-- Protected by ON CONFLICT (id) DO NOTHING so existing production records are never overwritten.
INSERT INTO public.shops (id, name, address, rating)
VALUES
    ('urban_gents_barber', 'Urban Gents Barber', '12th Main, Indiranagar, Bangalore', '4.8'),
    ('glamour_lounge', 'Glamour Lounge', 'Indiranagar, Bangalore', '4.8')
ON CONFLICT (id) DO NOTHING;

INSERT INTO public.services (id, shop_id, name, category, price_paise, duration_minutes, description)
VALUES
    ('s1', 'glamour_lounge', 'Hair Wash', 'Salon', 30000, 25, 'Standard wash and conditioning'),
    ('s2', 'glamour_lounge', 'Hair Spa', 'Salon', 70000, 45, 'Deep conditioning treatment'),
    ('s3', 'glamour_lounge', 'Facial', 'Salon', 80000, 40, 'Rejuvenating herbal facial'),
    ('srv_haircut', 'urban_gents_barber', 'Haircut', 'Barber', 35000, 30, 'Precision fade & styling'),
    ('srv_beard', 'urban_gents_barber', 'Beard Sculpting', 'Barber', 30000, 20, 'Beard trim and shape')
ON CONFLICT (id) DO NOTHING;
