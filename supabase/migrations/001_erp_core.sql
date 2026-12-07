-- =====================================================================
-- NHS ERP : Core migration (Products, Inventory, POS, Sales)
-- Run once in the Supabase SQL Editor. Idempotent: safe to re-run.
-- Does NOT drop or delete any existing data.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- 1. PROFILES (roles)  -- first user ever becomes admin, others staff
-- ---------------------------------------------------------------------
create table if not exists public.profiles (
  id          uuid primary key references auth.users(id) on delete cascade,
  full_name   text,
  email       text,
  role        text not null default 'staff' check (role in ('admin','staff')),
  created_at  timestamptz not null default now()
);

-- Backfill profiles for users that already exist (earliest user -> admin).
insert into public.profiles (id, full_name, email, role)
select u.id,
       coalesce(u.raw_user_meta_data->>'full_name', split_part(u.email,'@',1)),
       u.email,
       case when u.id = (select id from auth.users order by created_at asc limit 1)
              and not exists (select 1 from public.profiles where role = 'admin')
            then 'admin' else 'staff' end
from auth.users u
on conflict (id) do nothing;

create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, full_name, email, role)
  values (
    new.id,
    coalesce(new.raw_user_meta_data->>'full_name', split_part(new.email,'@',1)),
    new.email,
    case when exists (select 1 from public.profiles where role = 'admin')
         then 'staff' else 'admin' end
  )
  on conflict (id) do nothing;
  return new;
end $$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin');
$$;

-- ---------------------------------------------------------------------
-- 2. SETTINGS (single row)
-- ---------------------------------------------------------------------
create table if not exists public.settings (
  id              int primary key default 1 check (id = 1),
  business_name   text not null default 'NHS ERP',
  currency_symbol text not null default '৳',
  tax_rate        numeric(5,2) not null default 0 check (tax_rate >= 0 and tax_rate <= 100),
  updated_at      timestamptz not null default now()
);
insert into public.settings (id) values (1) on conflict (id) do nothing;

-- ---------------------------------------------------------------------
-- 3. CATEGORIES & PRODUCTS
-- ---------------------------------------------------------------------
create table if not exists public.categories (
  id          uuid primary key default gen_random_uuid(),
  name        text not null check (length(trim(name)) > 0),
  created_at  timestamptz not null default now()
);
create unique index if not exists categories_name_uq on public.categories (lower(name));

create table if not exists public.products (
  id               uuid primary key default gen_random_uuid(),
  name             text not null check (length(trim(name)) > 0),
  sku              text not null check (length(trim(sku)) > 0),
  barcode          text,
  category_id      uuid references public.categories(id) on delete set null,
  brand            text,
  purchase_price   numeric(12,2) not null default 0 check (purchase_price >= 0),
  selling_price    numeric(12,2) not null check (selling_price > 0),
  current_stock    integer not null default 0 check (current_stock >= 0),
  low_stock_level  integer not null default 5 check (low_stock_level >= 0),
  image_url        text,
  description      text,
  status           text not null default 'active' check (status in ('active','inactive')),
  deleted_at       timestamptz,                       -- soft delete
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
-- Uniqueness applies only to non-deleted products (so a SKU can be reused after delete).
create unique index if not exists products_sku_uq     on public.products (lower(sku))  where deleted_at is null;
create unique index if not exists products_barcode_uq on public.products (barcode)     where deleted_at is null and barcode is not null and barcode <> '';
create index if not exists products_name_idx     on public.products (lower(name));
create index if not exists products_category_idx on public.products (category_id);
create index if not exists products_status_idx   on public.products (status) where deleted_at is null;

create or replace function public.touch_updated_at()
returns trigger language plpgsql as $$
begin new.updated_at = now(); return new; end $$;

drop trigger if exists products_touch on public.products;
create trigger products_touch before update on public.products
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- 4. STOCK MOVEMENTS (append-only ledger)
-- ---------------------------------------------------------------------
create table if not exists public.stock_movements (
  id               uuid primary key default gen_random_uuid(),
  product_id       uuid not null references public.products(id),
  previous_stock   integer not null,
  new_stock        integer not null check (new_stock >= 0),
  quantity_changed integer not null,                  -- signed (new - previous)
  movement_type    text not null check (movement_type in ('initial','stock_in','stock_out','adjustment','sale')),
  reason           text,
  reference_id     uuid,                              -- e.g. sale id
  created_by       uuid references public.profiles(id),
  created_at       timestamptz not null default now()
);
create index if not exists stock_mov_product_idx on public.stock_movements (product_id, created_at desc);
create index if not exists stock_mov_created_idx on public.stock_movements (created_at desc);

-- Stock may only change through our RPCs (which set this flag locally),
-- so nothing can modify stock silently with a plain UPDATE.
create or replace function public.guard_stock_change()
returns trigger language plpgsql as $$
begin
  if new.current_stock is distinct from old.current_stock
     and coalesce(current_setting('app.stock_rpc', true), '') <> 'on' then
    raise exception 'Stock can only be changed via stock movement functions';
  end if;
  return new;
end $$;

drop trigger if exists products_guard_stock on public.products;
create trigger products_guard_stock before update on public.products
  for each row execute function public.guard_stock_change();

-- Opening stock on product creation is logged automatically.
create or replace function public.log_initial_stock()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.current_stock > 0 then
    insert into public.stock_movements
      (product_id, previous_stock, new_stock, quantity_changed, movement_type, reason, created_by)
    values (new.id, 0, new.current_stock, new.current_stock, 'initial', 'Opening stock', auth.uid());
  end if;
  return new;
end $$;

drop trigger if exists products_initial_stock on public.products;
create trigger products_initial_stock after insert on public.products
  for each row execute function public.log_initial_stock();

-- ---------------------------------------------------------------------
-- 5. SALES, SALE ITEMS, PAYMENTS
-- ---------------------------------------------------------------------
create sequence if not exists public.invoice_seq start 1;

create table if not exists public.sales (
  id              uuid primary key default gen_random_uuid(),
  invoice_no      text not null unique,
  client_ref      uuid unique,                        -- idempotency key from the client
  customer_name   text,
  customer_phone  text,
  subtotal        numeric(12,2) not null check (subtotal >= 0),
  discount        numeric(12,2) not null default 0 check (discount >= 0),
  tax_rate        numeric(5,2)  not null default 0,
  tax_amount      numeric(12,2) not null default 0 check (tax_amount >= 0),
  total           numeric(12,2) not null check (total >= 0),
  status          text not null default 'completed' check (status in ('completed')),
  notes           text,
  created_by      uuid references public.profiles(id),
  created_at      timestamptz not null default now()
);
create index if not exists sales_created_idx on public.sales (created_at desc);

create table if not exists public.sale_items (
  id           uuid primary key default gen_random_uuid(),
  sale_id      uuid not null references public.sales(id) on delete cascade,
  product_id   uuid not null references public.products(id),
  product_name text not null,
  sku          text not null,
  unit_price   numeric(12,2) not null check (unit_price >= 0),
  unit_cost    numeric(12,2) not null default 0,
  quantity     integer not null check (quantity > 0),
  line_total   numeric(12,2) not null check (line_total >= 0)
);
create index if not exists sale_items_sale_idx    on public.sale_items (sale_id);
create index if not exists sale_items_product_idx on public.sale_items (product_id);

create table if not exists public.payments (
  id              uuid primary key default gen_random_uuid(),
  sale_id         uuid not null references public.sales(id) on delete cascade,
  method          text not null check (method in ('cash','card','mobile_banking','other')),
  amount          numeric(12,2) not null check (amount >= 0),     -- amount applied to the sale
  amount_received numeric(12,2) not null check (amount_received >= 0),
  change_amount   numeric(12,2) not null default 0 check (change_amount >= 0),
  created_at      timestamptz not null default now()
);
create index if not exists payments_sale_idx on public.payments (sale_id);

-- ---------------------------------------------------------------------
-- 6. RPC: adjust_stock  (admin only)
--    p_type: stock_in (+qty) | stock_out (-qty) | adjustment (set stock to qty)
-- ---------------------------------------------------------------------
create or replace function public.adjust_stock(
  p_product_id uuid, p_type text, p_quantity integer, p_reason text default null
) returns public.stock_movements
language plpgsql security definer set search_path = public as $$
declare
  v_prev int; v_new int; v_row public.stock_movements;
begin
  if auth.uid() is null then raise exception 'Not authenticated'; end if;
  if not public.is_admin() then raise exception 'Only admins can change stock'; end if;
  if p_type not in ('stock_in','stock_out','adjustment') then raise exception 'Invalid movement type'; end if;
  if p_quantity is null or p_quantity < 0 or (p_type <> 'adjustment' and p_quantity = 0) then
    raise exception 'Invalid quantity';
  end if;
  if p_type = 'adjustment' and coalesce(trim(p_reason),'') = '' then
    raise exception 'A reason is required for stock adjustments';
  end if;

  select current_stock into v_prev from public.products
   where id = p_product_id and deleted_at is null for update;
  if not found then raise exception 'Product not found'; end if;

  v_new := case p_type
             when 'stock_in'  then v_prev + p_quantity
             when 'stock_out' then v_prev - p_quantity
             else p_quantity end;
  if v_new < 0 then raise exception 'Insufficient stock: only % available', v_prev; end if;

  perform set_config('app.stock_rpc','on', true);
  update public.products set current_stock = v_new where id = p_product_id;

  insert into public.stock_movements
    (product_id, previous_stock, new_stock, quantity_changed, movement_type, reason, created_by)
  values (p_product_id, v_prev, v_new, v_new - v_prev, p_type, nullif(trim(p_reason),''), auth.uid())
  returning * into v_row;
  return v_row;
end $$;

-- ---------------------------------------------------------------------
-- 7. RPC: complete_sale  (atomic: sale + items + payment + stock + ledger)
--    p_items: [{"product_id": "...", "quantity": 2}, ...]
--    Prices are read from the DB, never trusted from the client.
-- ---------------------------------------------------------------------
create or replace function public.complete_sale(
  p_items           jsonb,
  p_discount        numeric,
  p_payment_method  text,
  p_amount_received numeric,
  p_customer_name   text default null,
  p_customer_phone  text default null,
  p_notes           text default null,
  p_client_ref      uuid default null
) returns uuid
language plpgsql security definer set search_path = public as $$
declare
  v_sale_id uuid; v_invoice text; v_tax_rate numeric;
  v_subtotal numeric := 0; v_discount numeric := coalesce(p_discount,0);
  v_tax numeric; v_total numeric; v_change numeric := 0;
  r record; v_prod record; v_new int;
begin
  if auth.uid() is null then raise exception 'Not authenticated'; end if;

  -- Idempotency: a retried/double-clicked request returns the same sale.
  if p_client_ref is not null then
    select id into v_sale_id from public.sales where client_ref = p_client_ref;
    if found then return v_sale_id; end if;
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0 then
    raise exception 'Cart is empty';
  end if;
  if p_payment_method not in ('cash','card','mobile_banking','other') then
    raise exception 'Invalid payment method';
  end if;
  if v_discount < 0 then raise exception 'Discount cannot be negative'; end if;

  select tax_rate into v_tax_rate from public.settings where id = 1;

  -- Merge duplicate lines and lock products in a stable order (prevents deadlocks).
  create temp table _cart on commit drop as
    select (e->>'product_id')::uuid as product_id, sum((e->>'quantity')::int) as qty
      from jsonb_array_elements(p_items) e group by 1;

  if exists (select 1 from _cart where qty is null or qty <= 0) then
    raise exception 'Invalid quantity in cart';
  end if;

  for r in select product_id, qty from _cart order by product_id loop
    select * into v_prod from public.products
     where id = r.product_id and deleted_at is null for update;
    if not found then raise exception 'A product in the cart no longer exists'; end if;
    if v_prod.status <> 'active' then raise exception '"%" is inactive', v_prod.name; end if;
    if v_prod.current_stock < r.qty then
      raise exception 'Insufficient stock for "%": % available, % requested',
        v_prod.name, v_prod.current_stock, r.qty;
    end if;
    v_subtotal := v_subtotal + v_prod.selling_price * r.qty;
  end loop;

  if v_discount > v_subtotal then raise exception 'Discount cannot exceed the subtotal'; end if;
  v_tax   := round((v_subtotal - v_discount) * v_tax_rate / 100, 2);
  v_total := v_subtotal - v_discount + v_tax;

  if p_payment_method = 'cash' then
    if p_amount_received is null or p_amount_received < v_total then
      raise exception 'Cash received is less than the total';
    end if;
    v_change := p_amount_received - v_total;
  else
    p_amount_received := v_total;
  end if;

  v_invoice := 'INV-' || to_char(now() at time zone 'Asia/Dhaka','YYYYMMDD') || '-'
               || lpad(nextval('public.invoice_seq')::text, 5, '0');

  insert into public.sales (invoice_no, client_ref, customer_name, customer_phone,
      subtotal, discount, tax_rate, tax_amount, total, notes, created_by)
  values (v_invoice, p_client_ref, nullif(trim(p_customer_name),''), nullif(trim(p_customer_phone),''),
      v_subtotal, v_discount, v_tax_rate, v_tax, v_total, nullif(trim(p_notes),''), auth.uid())
  returning id into v_sale_id;

  perform set_config('app.stock_rpc','on', true);

  for r in select product_id, qty from _cart order by product_id loop
    select * into v_prod from public.products where id = r.product_id;  -- already locked
    v_new := v_prod.current_stock - r.qty;

    insert into public.sale_items (sale_id, product_id, product_name, sku, unit_price, unit_cost, quantity, line_total)
    values (v_sale_id, v_prod.id, v_prod.name, v_prod.sku, v_prod.selling_price,
            v_prod.purchase_price, r.qty, v_prod.selling_price * r.qty);

    update public.products set current_stock = v_new where id = v_prod.id;

    insert into public.stock_movements
      (product_id, previous_stock, new_stock, quantity_changed, movement_type, reason, reference_id, created_by)
    values (v_prod.id, v_prod.current_stock, v_new, -r.qty, 'sale', 'Sale ' || v_invoice, v_sale_id, auth.uid());
  end loop;

  insert into public.payments (sale_id, method, amount, amount_received, change_amount)
  values (v_sale_id, p_payment_method, v_total, p_amount_received, v_change);

  return v_sale_id;
end $$;

-- ---------------------------------------------------------------------
-- 8. RPC: dashboard_summary  (all dashboard data in one round trip)
-- ---------------------------------------------------------------------
create or replace function public.dashboard_summary(p_tz text default 'Asia/Dhaka')
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_today_start timestamptz; v_result jsonb;
begin
  if auth.uid() is null then raise exception 'Not authenticated'; end if;
  v_today_start := date_trunc('day', now() at time zone p_tz) at time zone p_tz;

  select jsonb_build_object(
    'total_products',  (select count(*) from products where deleted_at is null),
    'total_stock',     (select coalesce(sum(current_stock),0) from products where deleted_at is null),
    'low_stock_count', (select count(*) from products where deleted_at is null and current_stock > 0 and current_stock <= low_stock_level),
    'out_of_stock_count', (select count(*) from products where deleted_at is null and current_stock = 0),
    'today_sales',     (select coalesce(sum(total),0) from sales where created_at >= v_today_start),
    'today_count',     (select count(*) from sales where created_at >= v_today_start),
    'total_sales',     (select coalesce(sum(total),0) from sales),
    'total_count',     (select count(*) from sales),
    'low_stock', coalesce((select jsonb_agg(x) from (
        select id, name, sku, current_stock, low_stock_level from products
         where deleted_at is null and current_stock <= low_stock_level
         order by current_stock asc, name limit 8) x), '[]'::jsonb),
    'best_sellers', coalesce((select jsonb_agg(x) from (
        select si.product_id, max(si.product_name) as name, sum(si.quantity)::int as qty, sum(si.line_total) as revenue
          from sale_items si group by si.product_id order by qty desc limit 5) x), '[]'::jsonb),
    'recent_sales', coalesce((select jsonb_agg(x) from (
        select s.id, s.invoice_no, s.total, s.created_at, s.customer_name,
               (select method from payments p where p.sale_id = s.id limit 1) as method
          from sales s order by s.created_at desc limit 6) x), '[]'::jsonb),
    'daily_sales', (select jsonb_agg(jsonb_build_object('day', d::date, 'total', coalesce(t.total,0)) order by d)
        from generate_series(((now() at time zone p_tz)::date - 6)::timestamp, (now() at time zone p_tz)::date::timestamp, interval '1 day') d
        left join (select (created_at at time zone p_tz)::date as day, sum(total) as total
                     from sales where created_at >= v_today_start - interval '6 days' group by 1) t
          on t.day = d::date)
  ) into v_result;
  return v_result;
end $$;

-- ---------------------------------------------------------------------
-- 9. ROW LEVEL SECURITY
-- ---------------------------------------------------------------------
alter table public.profiles        enable row level security;
alter table public.settings        enable row level security;
alter table public.categories      enable row level security;
alter table public.products        enable row level security;
alter table public.stock_movements enable row level security;
alter table public.sales           enable row level security;
alter table public.sale_items      enable row level security;
alter table public.payments        enable row level security;

-- profiles: everyone signed in can read; users can edit their own name; role changes need admin.
drop policy if exists profiles_select on public.profiles;
create policy profiles_select on public.profiles for select to authenticated using (true);
drop policy if exists profiles_update_admin on public.profiles;
create policy profiles_update_admin on public.profiles for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- settings
drop policy if exists settings_select on public.settings;
create policy settings_select on public.settings for select to authenticated using (true);
drop policy if exists settings_update on public.settings;
create policy settings_update on public.settings for update to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- categories
drop policy if exists categories_select on public.categories;
create policy categories_select on public.categories for select to authenticated using (true);
drop policy if exists categories_write on public.categories;
create policy categories_write on public.categories for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- products
drop policy if exists products_select on public.products;
create policy products_select on public.products for select to authenticated using (true);
drop policy if exists products_write on public.products;
create policy products_write on public.products for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

-- stock_movements / sales / sale_items / payments: read-only for clients.
-- All writes go through SECURITY DEFINER functions above.
drop policy if exists stock_movements_select on public.stock_movements;
create policy stock_movements_select on public.stock_movements for select to authenticated using (true);
drop policy if exists sales_select on public.sales;
create policy sales_select on public.sales for select to authenticated using (true);
drop policy if exists sale_items_select on public.sale_items;
create policy sale_items_select on public.sale_items for select to authenticated using (true);
drop policy if exists payments_select on public.payments;
create policy payments_select on public.payments for select to authenticated using (true);

-- Function execution: signed-in users only.
revoke all on function public.adjust_stock(uuid,text,integer,text) from public, anon;
revoke all on function public.complete_sale(jsonb,numeric,text,numeric,text,text,text,uuid) from public, anon;
revoke all on function public.dashboard_summary(text) from public, anon;
grant execute on function public.adjust_stock(uuid,text,integer,text) to authenticated;
grant execute on function public.complete_sale(jsonb,numeric,text,numeric,text,text,text,uuid) to authenticated;
grant execute on function public.dashboard_summary(text) to authenticated;
grant execute on function public.is_admin() to authenticated;

-- ---------------------------------------------------------------------
-- 10. STORAGE: product images (public read, admin write)
-- ---------------------------------------------------------------------
insert into storage.buckets (id, name, public)
values ('product-images', 'product-images', true)
on conflict (id) do nothing;

drop policy if exists "product images admin insert" on storage.objects;
create policy "product images admin insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'product-images' and public.is_admin());
drop policy if exists "product images admin update" on storage.objects;
create policy "product images admin update" on storage.objects for update to authenticated
  using (bucket_id = 'product-images' and public.is_admin());
drop policy if exists "product images admin delete" on storage.objects;
create policy "product images admin delete" on storage.objects for delete to authenticated
  using (bucket_id = 'product-images' and public.is_admin());

-- ---------------------------------------------------------------------
-- 11. REALTIME (dashboard auto-refresh)
-- ---------------------------------------------------------------------
do $$
begin
  begin alter publication supabase_realtime add table public.products;        exception when others then null; end;
  begin alter publication supabase_realtime add table public.sales;           exception when others then null; end;
  begin alter publication supabase_realtime add table public.stock_movements; exception when others then null; end;
end $$;
