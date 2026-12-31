import assert from 'node:assert/strict';
import { webcrypto } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { runInNewContext } from 'node:vm';

// Exercise the exact read-only decoder shipped in the offline page in a
// separate process. Only generated test material ever enters this test.
const html = readFileSync(new URL('recovery-reader.html', import.meta.url), 'utf8');
assert.match(html,/connect-src 'none'/);
assert.doesNotMatch(html, /<script\s+src=|https?:\/\/|localStorage|indexedDB|innerHTML/);
const script = html.split('<script id="decoder">')[1].split('</script>')[0];
const read = runInNewContext(script + '\ndecodeBackup', {
  crypto: webcrypto, TextEncoder, TextDecoder, Uint8Array, atob,
});
const parts = [];
for await (const chunk of process.stdin) parts.push(chunk);
const { code, path } = JSON.parse(Buffer.concat(parts).toString('utf8'));
const data = await read(new Uint8Array(readFileSync(path)), code);
assert.equal(data.inventory.record.name, 'Joint home loan');
assert.equal(data.inventory.records.filter(r => r.archived).length, 1);
assert.equal(data.inventory.records.filter(r => r.fields.name === 'Travel card').length, 2);
assert.ok(data.inventory.statement);
assert.equal(data.inventory.schema, 3);
const attachment=data.inventory.records.find(r=>r.fields.name==='Reserve').filing;
assert.ok(attachment.jpeg.length>4000);
assert.equal(attachment.sources.length,1);
const broken = new Uint8Array(readFileSync(path));
broken[broken.length-1] ^= 1;
await assert.rejects(read(broken, code));
process.stdout.write('verified');
