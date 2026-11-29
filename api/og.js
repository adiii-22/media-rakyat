const fs = require('fs');
const path = require('path');

const SUPABASE_URL = 'https://blwxetaqqscreqgeuhjs.supabase.co';
const SUPABASE_ANON_KEY = 'sb_publishable_1GzTw4iV3lMKvD7VmrQRmw_YA1N5tHM';
const DEFAULT_ORIGIN = 'https://mediarakyatbersuara.web.id';

let cachedHtml = null;

function getTemplateHtml() {
  if (cachedHtml && process.env.NODE_ENV === 'production') return cachedHtml;
  const htmlPath = path.join(process.cwd(), 'templates', 'index.html');
  cachedHtml = fs.readFileSync(htmlPath, 'utf8');
  return cachedHtml;
}

function escapeHtmlAttr(str) {
  return String(str || '')
    .replace(/&/g, '&amp;')
    .replace(/"/g, '&quot;')
    .replace(/</g, '&lt;')
    .replace(/>/g, '&gt;');
}

function buildSnippet(content, maxLen = 160) {
  const clean = String(content || '')
    .replace(/<[^>]*>/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();
  if (!clean) return 'Portal Berita & Informasi Terkini';
  return clean.length > maxLen ? clean.slice(0, maxLen - 3).trimEnd() + '...' : clean;
}

function extractArticleSlug(reqUrl) {
  try {
    const parsed = new URL(reqUrl || '/', DEFAULT_ORIGIN);
    const beritaParam = (parsed.searchParams.get('berita') || '').trim();
    if (beritaParam) return beritaParam.replace(/^\/+|\/+$/g, '');

    const pParam = (parsed.searchParams.get('p') || '').trim();
    if (pParam && pParam !== '/' && !pParam.startsWith('/category/') && !pParam.startsWith('/publikasi')) {
      return pParam.replace(/^\/+|\/+$/g, '');
    }

    const pathname = parsed.pathname.replace(/^\/+|\/+$/g, '');
    if (
      pathname &&
      pathname !== 'index.html' &&
      !pathname.startsWith('category/') &&
      !pathname.startsWith('publikasi') &&
      !pathname.startsWith('admin') &&
      !pathname.startsWith('api/') &&
      !pathname.includes('.')
    ) {
      const cleanSlug = pathname.startsWith('berita/') ? pathname.slice(7) : pathname;
      return decodeURIComponent(cleanSlug.replace(/^\/+|\/+$/g, ''));
    }
  } catch (_) {}
  return '';
}

async function fetchArticleBySlug(slug) {
  if (!slug) return null;
  const endpoint =
    `${SUPABASE_URL}/rest/v1/articles` +
    `?slug=eq.${encodeURIComponent(slug)}` +
    `&select=title,content,image_url,slug` +
    `&limit=1`;
  const resp = await fetch(endpoint, {
    headers: {
      apikey: SUPABASE_ANON_KEY,
      Authorization: `Bearer ${SUPABASE_ANON_KEY}`,
    },
  });
  if (!resp.ok) return null;
  const rows = await resp.json();
  return Array.isArray(rows) && rows.length > 0 ? rows[0] : null;
}

function injectMetaTags(html, meta) {
  const titleEsc = escapeHtmlAttr(meta.title);
  const descEsc = escapeHtmlAttr(meta.description);
  const imageEsc = escapeHtmlAttr(meta.image);
  const urlEsc = escapeHtmlAttr(meta.url);
  const typeEsc = escapeHtmlAttr(meta.type);
  const imgType = /\.png(\?|$)/i.test(meta.image) ? 'image/png' : (/\.webp(\?|$)/i.test(meta.image) ? 'image/webp' : 'image/jpeg');

  const ogBlock = [
    `<title>${titleEsc}</title>`,
    `<link rel="canonical" href="${urlEsc}" />`,
    `<meta property="og:locale" content="id_ID" />`,
    `<meta property="og:type" content="${typeEsc}" />`,
    `<meta property="og:title" content="${titleEsc}" />`,
    `<meta property="og:description" content="${descEsc}" />`,
    `<meta property="og:url" content="${urlEsc}" />`,
    `<meta property="og:site_name" content="Media Info Publik" />`,
    `<meta property="og:image" content="${imageEsc}" />`,
    `<meta property="og:image:secure_url" content="${imageEsc}" />`,
    `<meta property="og:image:type" content="${imgType}" />`,
    `<meta property="og:image:width" content="1200" />`,
    `<meta property="og:image:height" content="630" />`,
    `<meta name="twitter:card" content="summary_large_image" />`,
    `<meta name="twitter:title" content="${titleEsc}" />`,
    `<meta name="twitter:description" content="${descEsc}" />`,
    `<meta name="twitter:image" content="${imageEsc}" />`,
  ].join('\n\t');

  return html.replace(/<title>[\s\S]*?<meta name="twitter:card"[^>]*>/i, ogBlock);
}

module.exports = async function handler(req, res) {
  try {
    let html = getTemplateHtml();
    const proto = (req.headers['x-forwarded-proto'] || 'https').split(',')[0].trim();
    const host = (req.headers['x-forwarded-host'] || req.headers.host || '').split(',')[0].trim();
    const origin = host ? `${proto}://${host}` : DEFAULT_ORIGIN;

    const slug = extractArticleSlug(req.url);
    const article = slug ? await fetchArticleBySlug(slug).catch(() => null) : null;

    if (article) {
      let imgUrl = String(article.image_url || '').trim();
      if (imgUrl.startsWith('/')) imgUrl = `${origin}${imgUrl}`;
      if (!/^https?:\/\//i.test(imgUrl)) imgUrl = `${origin}/assets/logo-mip.jpg?v=2`;

      html = injectMetaTags(html, {
        type: 'article',
        title: `${article.title || 'Berita'} — Media Info Publik`,
        description: buildSnippet(article.content),
        image: imgUrl,
        url: `${origin}/berita/${encodeURIComponent(article.slug || slug)}`,
      });
    } else {
      html = injectMetaTags(html, {
        type: 'website',
        title: 'Media Info Publik',
        description: 'Portal Berita & Informasi Terkini — Aktual & Berimbang',
        image: `${origin}/assets/logo-mip.jpg?v=2`,
        url: `${origin}/`,
      });
    }

    res.statusCode = 200;
    res.setHeader('Content-Type', 'text/html; charset=utf-8');
    res.setHeader('Cache-Control', 'public, s-maxage=60, stale-while-revalidate=300');
    res.end(html);
  } catch (err) {
    res.statusCode = 500;
    res.setHeader('Content-Type', 'text/plain; charset=utf-8');
    res.end('Internal Server Error');
  }
};
