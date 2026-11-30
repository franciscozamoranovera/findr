// ============================================================================
// findr · Sube las fotos de RedSalud a R2 (cdn.findr.cl) usando el Worker medicos-cdn
//
// Uso (desde la raíz del proyecto findr_it-astro, en tu terminal):
//   node scripts/subir-fotos-redsalud.mjs            → prueba con 1 médico (Mauro Rodríguez)
//   node scripts/subir-fotos-redsalud.mjs --todos    → sube los 53
//   node scripts/subir-fotos-redsalud.mjs --ids=<uuid>,<uuid>  → sube solo esos
//
// Qué hace por cada médico de scripts/fotos-redsalud.json:
//   1) descarga la foto original desde redsalud.cl
//   2) la reduce a 600 px de ancho y la convierte a JPEG (calidad 85) con sharp
//   3) la sube al Worker → queda en https://cdn.findr.cl/doctors/<id>/profile/avatar.jpg
// No toca Supabase: al final deja scripts/fotos-subidas.json con lo que se subió bien.
// ============================================================================
import { readFile, writeFile } from 'node:fs/promises';
import sharp from 'sharp';

const WORKER = 'https://medicos-cdn.findritchile.workers.dev';

// Clave del Worker: se lee de .findr-upload-tokens (archivo local, ignorado por git)
const tokens = Object.fromEntries(
  (await readFile(new URL('../.findr-upload-tokens', import.meta.url), 'utf8'))
    .split('\n').filter(l => l.includes('=') && !l.startsWith('#'))
    .map(l => [l.slice(0, l.indexOf('=')).trim(), l.slice(l.indexOf('=') + 1).trim()])
);
const UPLOAD_TOKEN = tokens.WORKER_UPLOAD_TOKEN;
if (!UPLOAD_TOKEN) throw new Error('Falta WORKER_UPLOAD_TOKEN en .findr-upload-tokens');
const todos = process.argv.includes('--todos');
// --ids=uuid1,uuid2 → sube solo esos médicos (por ejemplo, para rehacer algunas fotos)
const ids = process.argv.find(a => a.startsWith('--ids='))?.slice(6).split(',').filter(Boolean);
const lista = JSON.parse(await readFile(new URL('./fotos-redsalud.json', import.meta.url), 'utf8'));
const objetivo = todos ? lista
  : ids ? lista.filter(m => ids.includes(m.id))
  : lista.filter(m => m.id === '20f1e2e1-8f31-47a3-ae4b-84ba2bf04308');
if (ids && objetivo.length !== ids.length) throw new Error(`--ids: ${ids.length} pedidos, ${objetivo.length} encontrados en fotos-redsalud.json`);

const ok = [], errores = [];
for (const m of objetivo) {
  try {
    const r = await fetch(m.foto, { headers: { 'User-Agent': 'Mozilla/5.0 (Macintosh) findr-sync' } });
    if (!r.ok) throw new Error(`descarga ${r.status}`);
    const original = Buffer.from(await r.arrayBuffer());

    const jpg = await sharp(original)
      .rotate()                                   // respeta la orientación EXIF
      .resize({ width: 600, withoutEnlargement: true })
      .flatten({ background: '#ffffff' })         // PNG con transparencia → fondo blanco
      .jpeg({ quality: 85, mozjpeg: true })
      .toBuffer();

    const fd = new FormData();
    fd.append('file', new File([jpg], 'avatar.jpg', { type: 'image/jpeg' }));
    fd.append('doctor_id', m.id);
    fd.append('type', 'avatar');
    const resp = await fetch(WORKER, { method: 'POST', body: fd, headers: { 'X-Upload-Token': UPLOAD_TOKEN } });
    const j = await resp.json().catch(() => ({}));
    if (!resp.ok || !j.success) throw new Error(`worker ${resp.status} ${j.error || ''}`);

    ok.push({ id: m.id, url: j.url, kb: Math.round(jpg.length / 1024) });
    console.log(`✅ ${m.nombre}  ${Math.round(jpg.length / 1024)} KB  ${j.url}`);
  } catch (e) {
    errores.push({ id: m.id, nombre: m.nombre, error: String(e.message || e) });
    console.log(`❌ ${m.nombre}  ${e.message || e}`);
  }
  await new Promise(r => setTimeout(r, 300)); // sin apuro, para no saturar a RedSalud
}

await writeFile(new URL('./fotos-subidas.json', import.meta.url), JSON.stringify({ ok, errores }, null, 1));
console.log(`\nListo: ${ok.length} subidas, ${errores.length} con error. Detalle en scripts/fotos-subidas.json`);
