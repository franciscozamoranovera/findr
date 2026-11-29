// ============================================================================
// findr · Corrige fotos de médicos ya subidas a R2 (cdn.findr.cl) — 29-nov-2026
//
// 1) ESTIRADAS: RedSalud publica algunos retratos verticales forzados a 600x600
//    (caras ensanchadas). Se reescala el ancho x0.8 a partir del original.
// 2) PESADAS: fotos antiguas guardadas como PNG de 150 KB a 1,2 MB con nombre .jpg.
//    Se reducen a máx. 600 px de ancho y se pasan a JPEG.
// Uso (raíz del proyecto):  node scripts/corregir-fotos.mjs
// No toca Supabase: deja scripts/fotos-corregidas.json con lo que subió bien.
// ============================================================================
import { readFile, writeFile } from 'node:fs/promises';
import sharp from 'sharp';

const WORKER = 'https://medicos-cdn.findritchile.workers.dev';
const UA = { 'User-Agent': 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 Chrome/120 Safari/537.36' };
const FACTOR = 0.8;
const tokens = Object.fromEntries(
  (await readFile(new URL('../.findr-upload-tokens', import.meta.url), 'utf8'))
    .split('\n').filter(l => l.includes('=')).map(l => [l.slice(0, l.indexOf('=')).trim(), l.slice(l.indexOf('=') + 1).trim()])
);
const UPLOAD_TOKEN = tokens.WORKER_UPLOAD_TOKEN;
if (!UPLOAD_TOKEN) throw new Error('Falta WORKER_UPLOAD_TOKEN en .findr-upload-tokens');

const lista = JSON.parse(await readFile(new URL('./fotos-redsalud.json', import.meta.url), 'utf8'));
// Posiciones (1-based) en fotos-redsalud.json revisadas a ojo como estiradas
const ESTIRADAS = [5, 6, 7, 8, 12, 13, 18, 26, 28, 33, 35, 36, 37, 41, 43, 51, 52];
const PESADAS = [
  '5a79b3e3-0db4-4874-9a30-e4d69c4a52ce', 'ad69757d-03cc-44cb-87ad-458bcc441d24',
  'c51ea87e-b354-4ee1-bf31-dab899e9c4b8', '43489479-1a29-46f9-825d-4229af3830c8',
];
const cdn = id => `https://cdn.findr.cl/doctors/${id}/profile/avatar.jpg`;
const bajar = async (url, h = {}) => { const r = await fetch(url, { headers: h }); if (!r.ok) throw new Error(`${r.status} ${url}`); return Buffer.from(await r.arrayBuffer()); };
const aJpeg = img => img.resize({ width: 600, withoutEnlargement: true }).flatten({ background: '#ffffff' }).jpeg({ quality: 85, mozjpeg: true }).toBuffer();

const trabajos = [
  ...ESTIRADAS.map(n => ({ id: lista[n - 1].id, nombre: lista[n - 1].nombre, tipo: 'estirada', origen: lista[n - 1].foto })),
  ...PESADAS.map(id => ({ id, nombre: id, tipo: 'pesada', origen: cdn(id) })),
];
const ok = [], errores = [];
for (const t of trabajos) {
  try {
    const orig = await bajar(t.origen, t.tipo === 'estirada' ? UA : {});
    const m = await sharp(orig).metadata();
    let img = sharp(orig);
    if (t.tipo === 'estirada') img = sharp(await img.resize(Math.round(m.width * FACTOR), m.height, { fit: 'fill' }).toBuffer());
    const jpg = await aJpeg(img);
    const fd = new FormData();
    fd.append('file', new Blob([jpg], { type: 'image/jpeg' }), 'avatar.jpg');
    fd.append('doctor_id', t.id); fd.append('type', 'avatar');
    const resp = await fetch(WORKER, { method: 'POST', body: fd, headers: { 'X-Upload-Token': UPLOAD_TOKEN } });
    if (!resp.ok) throw new Error(`Worker ${resp.status}: ${await resp.text()}`);
    const fin = await sharp(jpg).metadata();
    ok.push({ id: t.id, tipo: t.tipo, antes: `${m.width}x${m.height} ${Math.round(orig.length / 1024)}KB`, despues: `${fin.width}x${fin.height} ${Math.round(jpg.length / 1024)}KB` });
    console.log(`✅ ${t.tipo.padEnd(8)} ${t.nombre.slice(0, 40).padEnd(40)} ${ok.at(-1).antes} → ${ok.at(-1).despues}`);
  } catch (e) { errores.push({ id: t.id, error: e.message }); console.log(`❌ ${t.nombre}: ${e.message}`); }
}
await writeFile(new URL('./fotos-corregidas.json', import.meta.url), JSON.stringify({ ok, errores }, null, 1));
console.log(`\nListo: ${ok.length} corregidas, ${errores.length} con error.`);
