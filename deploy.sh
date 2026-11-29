#!/bin/bash
set -e

echo "=== Deploy Plano Aberto Filmes ==="

echo "[1/4] Parando PM2..."
pm2 stop all

echo "[2/4] Atualizando código..."
git pull origin main

echo "[3/4] Populando slugs de vídeos e artigos sem slug..."
node -e "
const db = require('./db/database');
(async () => {
  await db.init();

  function makeSlug(t) {
    return String(t || '')
      .toLowerCase()
      .normalize('NFD').replace(/[\u0300-\u036f]/g, '')
      .replace(/[^a-z0-9]+/g, '-')
      .replace(/-{2,}/g, '-')
      .replace(/^-+/, '').replace(/-+$/, '');
  }

  // Garantir que colunas slug existem (migration manual caso server ainda não reiniciou)
  try { db.prepare('ALTER TABLE videos ADD COLUMN slug TEXT').run(); console.log('Coluna slug adicionada em videos'); }
  catch(e) { console.log('Coluna slug em videos ja existe'); }
  try { db.prepare('ALTER TABLE articles ADD COLUMN slug TEXT').run(); console.log('Coluna slug adicionada em articles'); }
  catch(e) { console.log('Coluna slug em articles ja existe'); }

  // Videos
  const videos = db.prepare('SELECT id, title FROM videos WHERE slug IS NULL OR slug = \"\"').all();
  console.log('Videos sem slug:', videos.length);
  for (const v of videos) {
    let slug = makeSlug(v.title);
    const ex = db.prepare('SELECT id FROM videos WHERE slug = ? AND id != ?').get(slug, v.id);
    if (ex) slug = slug + '-' + v.id;
    db.prepare('UPDATE videos SET slug = ? WHERE id = ?').run(slug, v.id);
    console.log('  video id=' + v.id + ' => ' + slug);
  }

  // Articles
  const articles = db.prepare('SELECT id, title FROM articles WHERE slug IS NULL OR slug = \"\"').all();
  console.log('Artigos sem slug:', articles.length);
  for (const a of articles) {
    let slug = makeSlug(a.title);
    const ex = db.prepare('SELECT id FROM articles WHERE slug = ? AND id != ?').get(slug, a.id);
    if (ex) slug = slug + '-' + a.id;
    db.prepare('UPDATE articles SET slug = ? WHERE id = ?').run(slug, a.id);
    console.log('  artigo id=' + a.id + ' => ' + slug);
  }

  console.log('Slugs populados com sucesso!');
})().catch(e => { console.error('ERRO:', e.message); process.exit(1); });
"

echo "[4/4] Reiniciando PM2..."
pm2 restart all

echo "=== Deploy concluido! ==="
