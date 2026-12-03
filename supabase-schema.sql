-- Jalankan SQL ini di Supabase Dashboard -> SQL Editor
-- Membuat tabel articles dan bucket storage untuk gambar berita

create table if not exists public.articles (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  slug text unique not null,
  excerpt text,
  content text not null,
  category text not null default 'Nasional',
  category_slug text not null default 'nasional',
  categories jsonb not null default '[]'::jsonb,
  category_slugs text[] not null default array['nasional']::text[],
  author text not null default 'Redaksi Media Rakyat Bersuara',
  image_url text,
  images jsonb not null default '[]'::jsonb,
  user_id uuid references auth.users(id) on delete set null default auth.uid(),
  published boolean not null default true,
  is_headline boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.articles enable row level security;

grant select on public.articles to anon, authenticated;
grant insert, update, delete on public.articles to authenticated;

-- Publik boleh membaca artikel yang sudah dipublikasikan
create policy "Public can read published articles"
  on public.articles
  for select
  to anon, authenticated
  using (published = true);

-- Admin yang login boleh membaca semua artikel miliknya (termasuk draft)
create policy "Authenticated users can read own articles"
  on public.articles
  for select
  to authenticated
  using ((select auth.uid()) = user_id);

-- Admin yang login boleh membuat artikel atas user_id miliknya
create policy "Authenticated users can insert own articles"
  on public.articles
  for insert
  to authenticated
  with check ((select auth.uid()) = user_id);

-- Admin yang login boleh mengubah artikel miliknya
create policy "Authenticated users can update own articles"
  on public.articles
  for update
  to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- Admin yang login boleh menghapus artikel miliknya
create policy "Authenticated users can delete own articles"
  on public.articles
  for delete
  to authenticated
  using ((select auth.uid()) = user_id);

-- Bucket Storage untuk upload gambar berita
insert into storage.buckets (id, name, public)
values ('article-images', 'article-images', true)
on conflict (id) do nothing;

create policy "Public can view article images"
  on storage.objects
  for select
  to anon, authenticated
  using (bucket_id = 'article-images');

create policy "Authenticated users can upload article images"
  on storage.objects
  for insert
  to authenticated
  with check (bucket_id = 'article-images');

create policy "Authenticated users can update article images"
  on storage.objects
  for update
  to authenticated
  using (bucket_id = 'article-images')
  with check (bucket_id = 'article-images');

-- Migrasi multi-kategori untuk tabel yang sudah ada (aman dijalankan ulang)
alter table public.articles
  add column if not exists categories jsonb not null default '[]'::jsonb,
  add column if not exists category_slugs text[] not null default array['nasional']::text[];

update public.articles
set
  categories = jsonb_build_array(jsonb_build_object('name', category, 'slug', category_slug)),
  category_slugs = array[category_slug]
where jsonb_array_length(categories) = 0;

create index if not exists idx_articles_category_slugs on public.articles using gin (category_slugs);

-- Tabel Struktur Redaksi (untuk halaman /category/redaksi & Panel Admin)
create table if not exists public.redaksi (
  id uuid primary key default gen_random_uuid(),
  section text not null check (section in ('pusat', 'tim_khusus', 'perwakilan', 'lampung')),
  jabatan text not null,
  nama text not null default '-',
  keterangan text default '',
  sort_order int not null default 100,
  created_at timestamptz not null default now()
);

alter table public.redaksi enable row level security;

grant select on public.redaksi to anon, authenticated;
grant insert, update, delete on public.redaksi to authenticated;

create policy "Public can read redaksi"
  on public.redaksi
  for select
  to anon, authenticated
  using (true);

create policy "Authenticated users can insert redaksi"
  on public.redaksi
  for insert
  to authenticated
  with check (true);

create policy "Authenticated users can update redaksi"
  on public.redaksi
  for update
  to authenticated
  using (true)
  with check (true);

create policy "Authenticated users can delete redaksi"
  on public.redaksi
  for delete
  to authenticated
  using (true);


-- Kolom Berita Utama (headline)
alter table public.articles
  add column if not exists is_headline boolean not null default false;

create index if not exists idx_articles_is_headline on public.articles (is_headline) where is_headline = true;

-- Kolom multi-foto (foto pertama tetap disimpan di image_url)
alter table public.articles
  add column if not exists images jsonb not null default '[]'::jsonb;

-- Tabel Pengaturan Situs (Logo, Sertifikat, Iklan 10 Slot, Tema, & Profil Media)
create table if not exists public.site_settings (
  id text primary key default 'default',
  media_name text not null default 'Media Info Publik',
  whatsapp_number text not null default '',
  logo_url text not null default '/assets/logo-mip.jpg?v=2',
  certificate_image text not null default '',
  promo_ad_image text not null default '',
  top_ads jsonb not null default '["","","","","","","","","",""]'::jsonb,
  primary_color text not null default '#780000',
  accent_color text not null default '#C00000',
  about_who text not null default '',
  kode_etik text not null default '',
  pedoman_media_siber text not null default '',
  redaksi_content text not null default '',
  kontak_pengaduan text not null default '',
  updated_at timestamptz not null default now()
);

alter table public.site_settings enable row level security;

grant select on public.site_settings to anon, authenticated;
grant insert, update, delete on public.site_settings to authenticated;

drop policy if exists "Public can read site settings" on public.site_settings;
create policy "Public can read site settings"
  on public.site_settings
  for select
  to anon, authenticated
  using (true);

drop policy if exists "Authenticated users can insert site settings" on public.site_settings;
create policy "Authenticated users can insert site settings"
  on public.site_settings
  for insert
  to authenticated
  with check (true);

drop policy if exists "Authenticated users can update site settings" on public.site_settings;
create policy "Authenticated users can update site settings"
  on public.site_settings
  for update
  to authenticated
  using (true)
  with check (true);

insert into public.site_settings (id)
values ('default')
on conflict (id) do nothing;

-- Pembersihan kategori yang dihapus (opini, hukum, olahraga, pendidikan, ekonomi)
-- serta memastikan artikel berkategori kabar-daerah juga memiliki nasional
update public.articles
set
  category_slugs = (
    select coalesce(
      nullif(array_agg(distinct s), '{}'),
      array['nasional']::text[]
    )
    from unnest(
      case
        when 'kabar-daerah' = any(category_slugs) and not ('nasional' = any(category_slugs))
          then array_append(category_slugs, 'nasional')
        else category_slugs
      end
    ) as s
    where s in ('kabar-daerah', 'nasional', 'internasional')
  )
where not (category_slugs <@ array['kabar-daerah', 'nasional', 'internasional']::text[])
   or ('kabar-daerah' = any(category_slugs) and not ('nasional' = any(category_slugs)));

update public.articles
set
  category_slug = coalesce(category_slugs[1], 'nasional'),
  category = case coalesce(category_slugs[1], 'nasional')
    when 'kabar-daerah' then 'Kabar Daerah'
    when 'internasional' then 'Internasional'
    else 'Nasional'
  end,
  categories = (
    select jsonb_agg(
      jsonb_build_object(
        'name', case s
          when 'kabar-daerah' then 'Kabar Daerah'
          when 'internasional' then 'Internasional'
          else 'Nasional'
        end,
        'slug', s
      )
    )
    from unnest(category_slugs) as s
  )
where category_slug not in ('kabar-daerah', 'nasional', 'internasional')
   or not (category_slugs <@ array['kabar-daerah', 'nasional', 'internasional']::text[])
   or ('kabar-daerah' = any(category_slugs) and not ('nasional' = any(category_slugs)));
