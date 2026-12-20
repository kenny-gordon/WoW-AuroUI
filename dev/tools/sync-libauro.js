// Copy or verify the runtime files from the sibling LibAuro source project.
// Usage: node dev/tools/sync-libauro.js [--check]   (needs ../WoW-LibAuro beside this repository)
const fs = require('fs');
const path = require('path');

const root = path.resolve(__dirname, '..', '..');
const source = path.join(path.dirname(root), 'WoW-LibAuro');
const engine = path.join(root, 'AuroEngine');
const target = path.join(engine, 'Libs', 'LibAuro');
const libraries = ['AuroThrottle-1.0', 'AuroComm-1.0', 'AuroCodec-1.0',
  'AuroEvents-1.0', 'AuroClient-1.0'];
const files = ['LICENSE.txt', path.join('LibStub', 'LibStub.lua')];
for (const name of libraries) {
  for (const ext of ['lua', 'xml']) files.push(path.join(name, `${name}.${ext}`));
}
const check = process.argv.includes('--check');

if (!fs.existsSync(path.join(engine, 'AuroEngine.toc'))) {
  throw new Error(`Missing AuroEngine addon: ${engine}`);
}

for (const file of files) {
  const from = path.join(source, file);
  const to = path.join(target, file);
  if (!fs.existsSync(from)) throw new Error(`Missing LibAuro source: ${from}`);
  const data = fs.readFileSync(from);
  if (check) {
    if (!fs.existsSync(to) || !data.equals(fs.readFileSync(to))) {
      throw new Error(`Embedded LibAuro differs from its source: ${file}`);
    }
  } else {
    fs.mkdirSync(path.dirname(to), { recursive: true });
    fs.writeFileSync(to, data);
  }
}
console.log(`${check ? 'Verified' : 'Copied'} ${files.length} LibAuro runtime files.`);
