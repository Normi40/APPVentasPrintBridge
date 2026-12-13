const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');

const sourceDir = __dirname;
const outputDir = path.resolve(sourceDir, '..', '..', 'build', 'releases');
const archivePath = path.join(
  outputDir,
  'APPVentasPrintBridge-Linux-Setup.tar.gz',
);
const root = 'APPVentasPrintBridge-Linux-Setup';
const files = ['connector.py', 'Instalar.sh', 'Desinstalar.sh', 'README.md'];

function putString(buffer, value, offset, length) {
  buffer.write(value, offset, length, 'utf8');
}

function putOctal(buffer, value, offset, length) {
  const encoded = Math.trunc(value).toString(8).padStart(length - 1, '0');
  putString(buffer, encoded, offset, length - 1);
  buffer[offset + length - 1] = 0;
}

function makeHeader(name, size, mode) {
  const header = Buffer.alloc(512);
  putString(header, name, 0, 100);
  putOctal(header, mode, 100, 8);
  putOctal(header, 0, 108, 8);
  putOctal(header, 0, 116, 8);
  putOctal(header, size, 124, 12);
  putOctal(header, Math.floor(Date.now() / 1000), 136, 12);
  header.fill(0x20, 148, 156);
  putString(header, '0', 156, 1);
  putString(header, 'ustar\0', 257, 6);
  putString(header, '00', 263, 2);
  putString(header, 'root', 265, 32);
  putString(header, 'root', 297, 32);
  const checksum = header.reduce((sum, byte) => sum + byte, 0);
  putOctal(header, checksum, 148, 8);
  return header;
}

function appendFile(chunks, filename) {
  const data = fs.readFileSync(path.join(sourceDir, filename));
  const mode = filename.endsWith('.sh') || filename === 'connector.py' ? 0o755 : 0o644;
  chunks.push(makeHeader(`${root}/${filename}`, data.length, mode), data);
  const remainder = data.length % 512;
  if (remainder !== 0) chunks.push(Buffer.alloc(512 - remainder));
}

fs.mkdirSync(outputDir, { recursive: true });
const chunks = [];
for (const filename of files) appendFile(chunks, filename);
chunks.push(Buffer.alloc(1024));
fs.writeFileSync(archivePath, zlib.gzipSync(Buffer.concat(chunks), { level: 9 }));
console.log(`Creado: ${archivePath} (${fs.statSync(archivePath).size} bytes)`);

