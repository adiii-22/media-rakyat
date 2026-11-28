# Media Rakyat Bersuara

Portal berita statis **Media Rakyat Bersuara** (*Suara Rakyat, Suara Kebenaran*).

## Menjalankan Secara Lokal

```bash
npm start
```

Buka `http://localhost:4000/`.

## Deploy ke Vercel

Projek ini sudah dikonfigurasi dengan `vercel.json` (`outputDirectory: "public"` dan rewrite fallback ke `index.html` untuk rute kategori, pencarian, arsip, dan artikel).

### Menggunakan Vercel CLI

```bash
# Preview deployment
vercel

# Production deployment
vercel --prod
```

### Menggunakan GitHub Integration

1. Push repositori ini ke GitHub.
2. Import repositori di dashboard Vercel (`Framework Preset: Other`).
3. Klik **Deploy** (pengaturan `outputDirectory` dan `rewrites` otomatis terbaca dari `vercel.json`).
