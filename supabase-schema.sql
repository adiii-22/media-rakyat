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
  author text not null default 'Redaksi Media Rakyat Bersuara',
  image_url text,
  user_id uuid references auth.users(id) on delete set null default auth.uid(),
  published boolean not null default true,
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
