/**
 * GLAB-S15 - Capturas de evidencias con Playwright (Chromium de Chrome/Edge).
 *
 * Requisitos (una sola vez):
 *   cd scripts\capturas
 *   npm install
 *
 * Uso:
 *   node s15-captures.mjs --phase=all        (Actuator, Prometheus, Grafana)
 *   node s15-captures.mjs --phase=base       (solo Actuator + /actuator/prometheus)
 *   node s15-captures.mjs --phase=prometheus (solo Prometheus)
 *   node s15-captures.mjs --phase=grafana    (solo Grafana)
 *   node s15-captures.mjs --phase=failure    (Prometheus DOWN y dashboard en falla)
 *   node s15-captures.mjs --phase=recovery   (dashboard recuperado)
 *
 * Variable opcional: CHROME_PATH (ruta a chrome.exe o msedge.exe).
 * Salida: Lab_Microservicios\attachments\S15\S15-*.png
 */
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { chromium } from 'playwright-core';

const __dirname = path.dirname(fileURLToPath(import.meta.url));
const root = path.resolve(__dirname, '..', '..');
const outDir = path.join(root, 'Lab_Microservicios', 'attachments', 'S15');
fs.mkdirSync(outDir, { recursive: true });

const args = Object.fromEntries(
  process.argv.slice(2).map((a) => {
    const [k, v] = a.replace(/^--/, '').split('=');
    return [k, v ?? true];
  })
);
const phase = String(args.phase || 'all');

const GRAFANA = 'http://localhost:3000';
const PROMETHEUS = 'http://localhost:9090';
const GRAFANA_USER = process.env.GRAFANA_ADMIN_USER || 'admin';
const GRAFANA_PASSWORD = process.env.GRAFANA_ADMIN_PASSWORD || 'admin';

const browserCandidates = [
  process.env.CHROME_PATH,
  'C:\\Program Files\\Google\\Chrome\\Application\\chrome.exe',
  'C:\\Program Files (x86)\\Microsoft\\Edge\\Application\\msedge.exe',
  'C:\\Program Files\\Microsoft\\Edge\\Application\\msedge.exe'
].filter(Boolean);
const executablePath = browserCandidates.find((p) => fs.existsSync(p));
if (!executablePath) throw new Error('No se encontro Chrome ni Edge. Define CHROME_PATH.');

const services = [
  { name: 'cliente', port: 8081 },
  { name: 'categoria', port: 8082 },
  { name: 'producto', port: 8083 },
  { name: 'pedido', port: 8084 }
];

function out(file) {
  return path.join(outDir, file);
}

let page;
let taken = 0;

async function save(file, fullPage = true) {
  await page.screenshot({ path: out(file), fullPage });
  const size = fs.statSync(out(file)).size;
  if (size < 5000) throw new Error(`Captura sospechosamente pequena (${size} B): ${file}`);
  taken += 1;
  console.log(`  [${String(taken).padStart(2, '0')}] ${file} (${Math.round(size / 1024)} KB)`);
}

function bannerStyle() {
  return `
    html, body { margin: 0; background: #0b1220; color: #e2e8f0;
      font-family: "Segoe UI", system-ui, sans-serif; }
    .s15bar { position: sticky; top: 0; z-index: 9; padding: 14px 22px;
      background: #111c33; border-bottom: 3px solid #38bdf8; }
    .s15bar b { color: #38bdf8; font-size: 15px; letter-spacing: .4px; }
    .s15bar span { display: block; margin-top: 4px; color: #94a3b8; font-size: 13px;
      font-family: Consolas, monospace; }
    pre { margin: 18px 22px 40px; padding: 18px; background: #0f172a;
      border: 1px solid #1e293b; border-radius: 8px; font: 13px/1.55 Consolas, monospace;
      white-space: pre-wrap; word-break: break-word; }
    .s15note { margin: 0 22px; color: #fbbf24; font-size: 13px; font-family: Consolas, monospace; }
  `;
}

async function textShot(url, file, label, maxLines = 0) {
  const response = await page.goto(url, { waitUntil: 'load', timeout: 30000 });
  if (!response || response.status() >= 400) {
    throw new Error(`${url} respondio ${response ? response.status() : 'sin respuesta'}`);
  }
  await page.waitForTimeout(400);
  let text = await page.locator('body').innerText();
  try {
    text = JSON.stringify(JSON.parse(text), null, 2);
  } catch {
    /* texto plano (Prometheus) */
  }
  let note = '';
  const lines = text.split(/\r?\n/);
  if (maxLines > 0 && lines.length > maxLines) {
    note = `(vista recortada: ${maxLines} de ${lines.length} lineas; el archivo completo se valido con curl)`;
    text = lines.slice(0, maxLines).join('\n');
  }
  await page.evaluate(
    ({ text, note, url, label }) => {
      document.head.innerHTML = '';
      const style = document.createElement('style');
      style.textContent = window.__s15style;
      document.head.appendChild(style);
      document.body.innerHTML = '';
      const bar = document.createElement('div');
      bar.className = 's15bar';
      const b = document.createElement('b');
      b.textContent = label;
      const s = document.createElement('span');
      s.textContent = `GET ${url}`;
      bar.append(b, s);
      const pre = document.createElement('pre');
      pre.textContent = text;
      document.body.append(bar);
      if (note) {
        const p = document.createElement('p');
        p.className = 's15note';
        p.textContent = note;
        document.body.append(p);
      }
      document.body.append(pre);
    },
    { text, note, url, label }
  );
  await save(file);
}

async function grafanaLogin() {
  await page.goto(`${GRAFANA}/login`, { waitUntil: 'load', timeout: 30000 });
  await page.waitForTimeout(2000);
  await page.fill('input[name="user"]', GRAFANA_USER);
  await page.fill('input[name="password"]', GRAFANA_PASSWORD);
  await page.getByRole('button', { name: /log in/i }).first().click();
  await page.waitForTimeout(4000);
  // Grafana puede pedir cambiar la contrasena inicial: se omite con "Skip".
  const body = await page.locator('body').innerText().catch(() => '');
  if (/Update your password/i.test(body)) {
    await page.getByRole('button', { name: /^skip$/i }).first().click();
    await page.waitForTimeout(4000);
  }
  if (page.url().includes('/login')) throw new Error('No se pudo iniciar sesion en Grafana');
  console.log('  Grafana: sesion iniciada');
}

async function shot(url, file, waitMs = 3500) {
  await page.goto(url, { waitUntil: 'load', timeout: 45000 });
  await page.waitForTimeout(waitMs);
  await save(file);
}

async function grafanaDashboard(file, range = 'now-15m', waitMs = 6000) {
  // El dashboard ocupa mas de 900 px; se amplia el viewport para que la captura
  // muestre los 6 paneles completos (Grafana no crece con fullPage por su layout).
  await page.setViewportSize({ width: 1400, height: 1250 });
  await page.goto(
    `${GRAFANA}/d/microservicios-tecsup-s15/microservicios-tecsup?orgId=1&from=${range}&to=now&refresh=5s`,
    { waitUntil: 'load', timeout: 45000 }
  );
  await page.waitForTimeout(waitMs);
  // Cierra el modal de bienvenida si aparece.
  await page.keyboard.press('Escape').catch(() => {});
  await page.waitForTimeout(1200);
  await save(file);
  await page.setViewportSize({ width: 1400, height: 900 });
}

async function faseBase() {
  console.log('Fase base: Actuator y /actuator/prometheus');
  for (const s of services) {
    const base = `http://localhost:${s.port}`;
    await textShot(`${base}/actuator`, `S15-01-${s.name}-actuator.png`, `Actuator - ${s.name}-service`);
    await textShot(`${base}/actuator/health`, `S15-01-${s.name}-health.png`, `Health - ${s.name}-service`);
    await textShot(
      `${base}/actuator/metrics`,
      `S15-01-${s.name}-metrics.png`,
      `Metricas disponibles - ${s.name}-service`
    );
    await textShot(
      `${base}/actuator/prometheus`,
      `S15-02-${s.name}-prometheus.png`,
      `Prometheus endpoint - ${s.name}-service`,
      55
    );
  }
  await textShot(
    'http://localhost:8083/actuator/metrics/http.server.requests',
    'S15-03-producto-metrica-http.png',
    'Metrica concreta http.server.requests - producto-service'
  );
  for (const name of ['producto', 'pedido']) {
    const port = name === 'producto' ? 8083 : 8084;
    await textShot(
      `http://localhost:${port}/actuator/circuitbreakers`,
      `S15-03-${name}-circuitbreakers.png`,
      `Circuit breakers - ${name}-service`
    );
  }
}

async function fasePrometheus() {
  console.log('Fase Prometheus: targets y PromQL');
  await shot(`${PROMETHEUS}/targets`, 'S15-04-prometheus-targets-up.png', 5000);
  await shot(
    `${PROMETHEUS}/graph?g0.expr=up&g0.tab=1&g0.range_input=15m&g0.end_input=now`,
    'S15-04-prometheus-query-up.png',
    5000
  );
  await shot(
    `${PROMETHEUS}/graph?g0.expr=${encodeURIComponent(
      'sum by (job) (rate(http_server_requests_seconds_count[1m]))'
    )}&g0.tab=0&g0.range_input=15m&g0.end_input=now`,
    'S15-04-prometheus-query-http.png',
    5000
  );
}

async function faseGrafana() {
  console.log('Fase Grafana: inicio, data source y dashboard');
  await grafanaLogin();
  await shot(`${GRAFANA}/?orgId=1`, 'S15-05-grafana-home.png', 4000);

  await page.goto(`${GRAFANA}/connections/datasources/edit/prometheus-s15`, {
    waitUntil: 'load',
    timeout: 45000
  });
  await page.waitForTimeout(4000);
  const saveTest = page.getByRole('button', { name: /save\s*&\s*test/i }).first();
  await saveTest.click({ timeout: 15000 });
  await page.waitForTimeout(5000);
  const body = await page.locator('body').innerText();
  if (!/successfully connected|is working|connected/i.test(body)) {
    console.warn('  Aviso: no se encontro el mensaje de conexion exitosa; revisar la captura.');
  }
  await save('S15-05-grafana-datasource-save-test.png');

  await grafanaDashboard('S15-05-grafana-dashboard.png', 'now-15m', 8000);
}

async function faseFailure() {
  console.log('Fase falla: target DOWN y dashboard con la falla');
  await shot(`${PROMETHEUS}/targets?search=categoria`, 'S15-06-prometheus-target-down.png', 6000);
  await grafanaLogin();
  await grafanaDashboard('S15-06-grafana-dashboard-falla.png', 'now-5m', 8000);
}

async function faseRecovery() {
  console.log('Fase recuperacion: trafico suave y dashboard tras reiniciar categoria');
  const end = Date.now() + 15000;
  while (Date.now() < end) {
    await fetch('http://localhost:8080/api/productos/1').catch(() => {});
    await fetch('http://localhost:8080/api/pedidos/1').catch(() => {});
    await new Promise((r) => setTimeout(r, 300));
  }
  await grafanaLogin();
  await grafanaDashboard('S15-07-grafana-dashboard-recuperado.png', 'now-10m', 8000);
}

const runner = await chromium.launch({ executablePath, headless: true });
const context = await runner.newContext({ viewport: { width: 1400, height: 900 } });
page = await context.newPage();
await page.addInitScript(`window.__s15style = ${JSON.stringify(bannerStyle())}`);

try {
  if (phase === 'all' || phase === 'base') await faseBase();
  if (phase === 'all' || phase === 'prometheus') await fasePrometheus();
  if (phase === 'all' || phase === 'grafana') await faseGrafana();
  if (phase === 'dashboard') await (async () => {
    await grafanaLogin();
    await grafanaDashboard('S15-05-grafana-dashboard.png', 'now-15m', 8000);
  })();
  if (phase === 'failure') await faseFailure();
  if (phase === 'recovery') await faseRecovery();
  console.log(`\nListo: ${taken} capturas en ${outDir}`);
} finally {
  await runner.close();
}
