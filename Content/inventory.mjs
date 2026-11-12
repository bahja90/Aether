import fs from 'node:fs/promises';
import path from 'node:path';
import crypto from 'node:crypto';
import { Workbook, SpreadsheetFile, FileBlob } from '@oai/artifact-tool';

// Run in the Codex primary runtime. No R2 credentials or original-media downloads are needed.
const args = Object.fromEntries(process.argv.slice(2).reduce((pairs, value, i, all) => {
  if (value.startsWith('--')) pairs.push([value.slice(2), all[i + 1]]);
  return pairs;
}, []));
const sourceURL = 'https://pub-d4eb33962237430cb93ba7ef5996bdda.r2.dev/catalog.json';
const outputDir = path.resolve(args.output ?? 'outputs/aether-inventory');
const metadataPath = args.provenance ?? path.join(path.dirname(new URL(import.meta.url).pathname), 'provenance.json');
const metadata = JSON.parse(await fs.readFile(metadataPath, 'utf8'));
let manifest;
if (args.catalog) manifest = JSON.parse(await fs.readFile(args.catalog, 'utf8'));
else {
  const response = await fetch(sourceURL, { signal: AbortSignal.timeout(30000), redirect: 'error' });
  if (!response.ok) throw new Error(`Catalog HTTP ${response.status}`);
  const raw = await response.text();
  if (raw.length > 2 * 1024 * 1024) throw new Error('Catalog exceeds 2 MB');
  manifest = JSON.parse(raw);
}
if (manifest.version !== 3 || !Array.isArray(manifest.wallpapers) || manifest.wallpapers.length > 1000) throw new Error('Unsupported catalog');
const ids = new Set();
for (const item of manifest.wallpapers) {
  if (ids.has(item.id) || !/^[0-9a-f-]{36}$/i.test(item.id) || !item.remoteAsset || !item.variants?.length || typeof item.title !== 'string' || item.title.length > 200 || typeof item.category !== 'string') throw new Error('Invalid or duplicate catalog item');
  ids.add(item.id);
  for (const url of [item.remoteAsset.url, item.remoteAsset.thumbnailURL]) {
    const parsed = new URL(url);
    if (parsed.origin !== new URL(sourceURL).origin || parsed.username || parsed.password) throw new Error('Unexpected asset host');
  }
  if (!['Static', 'Animated'].includes(item.kind) || !Number.isSafeInteger(item.remoteAsset.byteCount) || item.remoteAsset.byteCount <= 0) throw new Error('Invalid asset metadata');
}
const fingerprint = crypto.createHash('sha256').update(JSON.stringify(manifest)).digest('hex');
const previousProvenance = {};
if (args.previous) {
  const previous = await SpreadsheetFile.importXlsx(await FileBlob.load(args.previous));
  const sources = previous.worksheets.getItem('Sources');
  const values = sources.getUsedRange().values;
  for (const row of values.slice(8)) {
    if (typeof row[0] === 'string' && /^[0-9a-f-]{36}$/i.test(row[0])) {
      previousProvenance[row[0]] = { creator: row[2], platform: row[3], model: row[4], processing: row[5], basis: row[6], licenseEvidence: row[7] };
    }
  }
}
const wb = Workbook.create();
const inventory = wb.worksheets.add('Inventory');
const sources = wb.worksheets.add('Sources');
const checked = new Date();
const berlinParts = Object.fromEntries(new Intl.DateTimeFormat('en-GB', { timeZone: 'Europe/Berlin', year: 'numeric', month: '2-digit', day: '2-digit', hour: '2-digit', minute: '2-digit', hourCycle: 'h23' }).formatToParts(checked).filter(p => p.type !== 'literal').map(p => [p.type, Number(p.value)]));
const displayedTime = new Date(Date.UTC(berlinParts.year, berlinParts.month - 1, berlinParts.day, berlinParts.hour, berlinParts.minute));
const rows = [...manifest.wallpapers].sort((a, b) => a.category.localeCompare(b.category) || a.title.localeCompare(b.title));
const mainRows = [], sourceRows = [];
for (const item of rows) {
  const variant = [...item.variants].sort((a, b) => b.pixelWidth * b.pixelHeight - a.pixelWidth * a.pixelHeight)[0];
  if (!(variant.pixelWidth > 0 && variant.pixelHeight > 0)) throw new Error('Invalid dimensions');
  const saved = previousProvenance[item.id] ?? {};
  const recorded = metadata.items[item.id] ?? {};
  const p = { ...recorded, ...saved, ...(item.provenance ?? {}) };
  const media = metadata.mediaByHash[item.remoteAsset.sha256] ?? {};
  const animated = item.kind === 'Animated';
  const fileURL = new URL(item.remoteAsset.url);
  const key = decodeURIComponent(fileURL.pathname.slice(1));
  mainRows.push([
    item.title, item.category, p.platform || 'Not recorded', animated ? 'Dynamic' : 'Static',
    `${variant.pixelWidth} × ${variant.pixelHeight}`, item.remoteAsset.byteCount / 1000000,
    animated ? media.fps ?? null : null, animated ? media.durationSeconds ?? null : null,
    fileURL.pathname.split('.').at(-1).toUpperCase(), item.collection,
    animated && !media.fps ? 'Video frame rate not recorded' : ''
  ]);
  sourceRows.push([
    item.id, item.title, p.creator || 'Not recorded', p.platform || 'Not recorded',
    p.model || 'Not recorded', p.processing || 'Not recorded', p.basis || 'Not recorded',
    p.licenseEvidence || 'Not attached', key, item.remoteAsset.url, item.remoteAsset.thumbnailURL,
    item.remoteAsset.sha256, variant.pixelWidth, variant.pixelHeight, item.remoteAsset.byteCount,
    media.codec || (animated ? 'Not recorded' : fileURL.pathname.split('.').at(-1).toUpperCase()),
  ]);
}
const last = Math.max(1, rows.length) + 8;
const literalText = matrix => matrix.map(row => row.map(value => typeof value === 'string' && value.startsWith('=') ? "'" + value : value));
function base(sheet, endColumn, widths) {
  sheet.showGridLines = false;
  sheet.tabColor = '#514174';
  const used = sheet.getRange(`A1:${endColumn}${Math.max(last, 9)}`);
  used.format.font = { name: 'Arial', size: 11, color: '#242332' };
  used.format.verticalAlignment = 'center';
  used.format.rowHeight = 26;
  widths.forEach((width, i) => sheet.getRangeByIndexes(0, i, Math.max(last, 9), 1).format.columnWidthPx = width);
  sheet.getRange(`A2:${endColumn}2`).format.rowHeight = 32;
  sheet.getRange('A2').format.font = { name: 'Arial', size: 16, bold: true, color: '#38294F' };
  sheet.getRange(`A3:${endColumn}3`).format.borders = { bottom: { style: 'thin', color: '#9A8DAF' } };
  sheet.freezePanes.freezeRows(8);
  sheet.freezePanes.freezeColumns(2);
}
base(inventory, 'K', [260, 155, 165, 100, 160, 100, 80, 110, 90, 160, 275]);
base(sources, 'P', [305, 260, 175, 165, 150, 245, 330, 170, 320, 650, 650, 500, 100, 100, 130, 115]);
inventory.getRange('A2').values = [['Aether Engine content inventory']];
inventory.getRange('A4:H4').values = [['Wallpapers', null, 'Static', null, 'Dynamic', null, 'Total MB', null]];
inventory.getRange('B4').formulas = [[`=COUNTA(A9:A${last})`]];
inventory.getRange('D4').formulas = [[`=COUNTIFS(D9:D${last},"Static")`]];
inventory.getRange('F4').formulas = [[`=COUNTIFS(D9:D${last},"Dynamic")`]];
inventory.getRange('H4').formulas = [[`=SUM(F9:F${last})`]];
inventory.getRange('B4:F4').setNumberFormat('0');
inventory.getRange('H4').setNumberFormat('#,##0.0');
for (const address of ['B4', 'D4', 'F4', 'H4']) inventory.getRange(address).format.horizontalAlignment = 'center';
inventory.getRange('A5').values = [['Last synchronized']];
inventory.getRange('B5').values = [[displayedTime]];
inventory.getRange('B5').setNumberFormat('yyyy-mm-dd hh:mm "Berlin"');
inventory.getRange('D5').values = [['Master copy checked hourly for changes to the R2 catalog.']];
inventory.getRange('A6').values = [['Keep catalog.json updated when adding or removing wallpapers. Downloaded Excel files are snapshots.']];
inventory.getRange('A8:K8').values = [['Name', 'Category', 'Created with', 'Type', 'Resolution (px)', 'Size (MB)', 'FPS', 'Duration (s)', 'Format', 'Collection', 'Notes']];
if (mainRows.length) inventory.getRange(`A9:K${last}`).values = literalText(mainRows);
inventory.getRange(`F9:H${last}`).format.horizontalAlignment = 'right';
inventory.getRange(`F9:F${last}`).setNumberFormat('#,##0.00');
inventory.getRange(`G9:H${last}`).setNumberFormat('0.##');
sources.getRange('A2').values = [['Sources and creation records']];
sources.getRange('A4').values = [['Catalog SHA-256']];
sources.getRange('B4').values = [[fingerprint]];
sources.getRange('A5').values = [['Source catalog']];
sources.getRange('B5').values = [[sourceURL]];
sources.getRange('A6').values = [['Creation platforms come from the supplied Adobe Firefly workflow. Exact generation models and license evidence were not supplied.']];
sources.getRange('A7').values = [['Edit creation records in Sources. They stay linked by content ID when the R2 catalog refreshes.']];
sources.getRange('A8:P8').values = [['Content ID', 'Name', 'Creator', 'Creation platform', 'Generation model', 'Processing', 'Platform evidence', 'License evidence', 'R2 object key', 'Download URL', 'Preview URL', 'SHA-256', 'Width (px)', 'Height (px)', 'Size (bytes)', 'Codec']];
if (sourceRows.length) sources.getRange(`A9:P${last}`).values = literalText(sourceRows);
sources.getRange(`M9:O${last}`).format.horizontalAlignment = 'right';
sources.getRange(`M9:O${last}`).setNumberFormat('#,##0');
for (const [sheet, end, name] of [[inventory, 'K', 'AetherInventory'], [sources, 'P', 'AetherSources']]) {
  const table = sheet.tables.add(`A8:${end}${Math.max(last, 9)}`, true, name);
  table.style = 'TableStyleLight1';
  table.showFilterButton = true;
  sheet.getRange(`A8:${end}8`).format = { fill: '#514174', font: { name: 'Arial', size: 11, bold: true, color: '#FFFFFF' }, horizontalAlignment: 'center', verticalAlignment: 'center', rowHeight: 34, wrapText: true };
  for (let r = 9; r <= last; r++) if (r % 2 === 0) sheet.getRange(`A${r}:${end}${r}`).format.fill = '#F3F0F7';
}
inventory.getRange(`C9:C${last}`).conditionalFormats.add('containsText', { text: 'Not recorded', format: { fill: '#FFF1CF', font: { color: '#825C1C' } } });
sources.getRange(`E9:H${last}`).conditionalFormats.add('containsText', { text: 'Not recorded', format: { fill: '#FFF1CF', font: { color: '#825C1C' } } });
wb.recalculate();
const summary = inventory.getRange('A4:H4').values;
if (summary[0][1] !== rows.length || summary[0][3] + summary[0][5] !== rows.length) throw new Error('Inventory totals mismatch');
const errors = await wb.inspect({ kind: 'match', searchTerm: '#REF!|#DIV/0!|#VALUE!|#NAME\\?|#NUM!|#NULL!|#SPILL!|#CALC!', options: { useRegex: true, maxResults: 30 }, maxChars: 2000 });
console.log(errors.ndjson);
if (args['verify-only'] !== 'yes') {
await fs.mkdir(outputDir, { recursive: true });
if (args.render !== 'no') {
  for (const [sheetName, range] of [['Inventory', 'A1:H15'], ['Sources', 'B8:H14']]) {
    const image = await wb.render({ sheetName, range, scale: 1.5, format: 'png' });
    await fs.writeFile(path.join(outputDir, sheetName + '-preview.png'), new Uint8Array(await image.arrayBuffer()));
  }
}
await (await SpreadsheetFile.exportXlsx(wb)).save(path.join(outputDir, 'Aether_Content_Inventory.xlsx'));
}
console.log(JSON.stringify({ count: rows.length, summary: summary[0], fingerprint, outputDir }));
