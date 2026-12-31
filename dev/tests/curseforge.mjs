// Runs dev/tools/curseforge.mjs against a stand-in for CurseForge on this
// computer, so nothing is uploaded: node dev/tests/curseforge.mjs
import assert from 'node:assert/strict';
import { spawn } from 'node:child_process';
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const folder = mkdtempSync(join(tmpdir(), 'auroui-curseforge-'));
const zip = join(folder, 'AuroUI-1.2.3.zip'), notes = join(folder, 'notes.md'), output = join(folder, 'output');
const bytes = Buffer.from([80, 75, 3, 4, 0, 255, 13, 10]);
writeFileSync(zip, bytes);
writeFileSync(notes, '### Fixed\n\n- A thing.\n');

let versions, answer, uploads;
const server = createServer(async (request, response) => {
    const chunks = [];
    for await (const chunk of request) chunks.push(chunk);
    assert.equal(request.headers['x-api-token'], 'test-token');
    if (request.url === '/api/game/versions') return response.end(JSON.stringify(versions));
    assert.equal(`${request.method} ${request.url}`, 'POST /api/projects/42/upload-file');
    const type = request.headers['content-type'];
    uploads.push(await new Response(Buffer.concat(chunks), { headers: { 'content-type': type } }).formData());
    response.statusCode = answer.status;
    response.end(answer.body);
});
await new Promise(ready => server.listen(0, '127.0.0.1', ready));

async function send(environment = {}) {
    uploads = [];
    writeFileSync(output, '');
    const child = spawn(process.execPath, ['dev/tools/curseforge.mjs', 'v1.2.3', zip, notes], { env: {
        PATH: process.env.PATH, GITHUB_OUTPUT: output, CF_API_TOKEN: 'test-token', CF_PROJECT_ID: '42',
        CF_URL: `http://127.0.0.1:${server.address().port}`, ...environment } });
    let text = '';
    child.stdout.on('data', part => { text += part; });
    child.stderr.on('data', part => { text += part; });
    const code = await new Promise(done => child.on('close', done));
    return { code, text, output: readFileSync(output, 'utf8') };
}

try {
    // The client's version: interface 16001 is 1.60.1.
    versions = [{ id: 7, name: '1.60.0' }, { id: 8, name: '1.60.1' }, { id: 9, name: '1.15.8' }];
    answer = { status: 200, body: '{"id":123}' };
    let result = await send();
    assert.equal(result.code, 0, result.text);
    assert.equal(result.output, 'file=123\n');
    assert.equal(uploads.length, 1);
    assert.deepEqual(JSON.parse(uploads[0].get('metadata')), { displayName: 'AuroUI 1.2.3',
        changelog: '### Fixed\n\n- A thing.', changelogType: 'markdown', gameVersions: [8], releaseType: 'release' });
    assert.equal(uploads[0].get('file').name, 'AuroUI-1.2.3.zip');
    assert.deepEqual(Buffer.from(await uploads[0].get('file').arrayBuffer()), bytes);

    // CurseForge refuses the file: no file number is passed on.
    answer = { status: 403, body: 'no' };
    result = await send();
    assert.equal(result.code, 1);
    assert.match(result.text, /HTTP 403/);
    assert.equal(result.output, '');

    // The game version is not listed, or a setting is missing: nothing is sent.
    versions = [{ id: 7, name: '1.60.0' }];
    result = await send();
    assert.equal(result.code, 1);
    assert.match(result.text, /called 1\.60\.1, found 0\. Nothing was uploaded/);
    assert.equal(uploads.length, 0);
    for (const missing of [{ CF_API_TOKEN: '' }, { CF_PROJECT_ID: '' }, { CF_PROJECT_ID: 'auroui' }]) {
        result = await send(missing);
        assert.equal(result.code, 1);
        assert.equal(uploads.length, 0);
    }
    console.log('AuroUI: CurseForge upload (against a stand-in server) passed');
} finally {
    server.close();
    rmSync(folder, { recursive: true });
}
