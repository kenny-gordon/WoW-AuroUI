// Sends a packaged release to CurseForge. Used by .github/workflows/release.yml
// after the GitHub release is made:
//   node dev/tools/curseforge.mjs vX.Y.Z AuroUI-X.Y.Z.zip notes.md
// Needs CF_API_TOKEN and CF_PROJECT_ID. CF_URL is for the test
// (dev/tests/curseforge.mjs), which runs this against a stand-in server.
// Nothing is sent unless CurseForge lists the game version in AuroEngine.toc.
import { appendFileSync, readFileSync } from 'node:fs';
import { basename } from 'node:path';

const stop = text => { console.error(`::error::${text}`); process.exit(1); };

const [tag, zip, notes] = process.argv.slice(2);
if (!/^v\d+\.\d+\.\d+$/.test(tag ?? '') || !zip || !notes) stop('Usage: curseforge.mjs vX.Y.Z archive.zip notes.md');
const { CF_API_TOKEN: token, CF_PROJECT_ID: project, CF_URL: url = 'https://wow.curseforge.com' } = process.env;
if (!token || !/^\d+$/.test(project ?? '')) stop('CF_API_TOKEN or CF_PROJECT_ID (a number) is missing.');

const changelog = readFileSync(notes, 'utf8').trim();
if (!changelog) stop(`${notes} is empty.`);
const archive = readFileSync(zip);

async function ask(path, options = {}, hint = 'Nothing was uploaded.') {
    try {
        const answer = await fetch(url + path, { ...options, headers: { 'X-Api-Token': token } });
        const text = await answer.text();
        if (!answer.ok) throw new Error(`HTTP ${answer.status}: ${text.slice(0, 300)}`);
        return JSON.parse(text);
    } catch (problem) {
        return stop(`CurseForge, ${path}: ${problem.message.replace(/\s+/g, ' ')} ${hint}`);
    }
}

// Interface 16001 is game version 1.60.1.
const number = Number(readFileSync('AuroEngine/AuroEngine.toc', 'utf8').match(/^## Interface: *(\d+)\s*$/m)?.[1]);
if (!number) stop('AuroEngine.toc has no single ## Interface number.');
const game = [Math.floor(number / 10000), Math.floor(number / 100) % 100, number % 100].join('.');
const ids = (await ask('/api/game/versions')).filter(version => version.name === game).map(version => version.id);
if (ids.length !== 1) stop(`Expected one CurseForge game version called ${game}, found ${ids.length}. Nothing was uploaded.`);

const form = new FormData();
form.append('metadata', JSON.stringify({
    displayName: `AuroUI ${tag.slice(1)}`,
    changelog,
    changelogType: 'markdown',
    gameVersions: ids,
    releaseType: tag.startsWith('v0.') ? 'beta' : 'release', // 0.x is an early version
}));
form.append('file', new Blob([archive], { type: 'application/zip' }), basename(zip));
const unsure = 'Check the files on the CurseForge project before running this again: it may have arrived.';
const { id } = await ask(`/api/projects/${project}/upload-file`, { method: 'POST', body: form }, unsure);
if (!Number.isInteger(id)) stop(`CurseForge gave no file number. ${unsure}`);
if (process.env.GITHUB_OUTPUT) appendFileSync(process.env.GITHUB_OUTPUT, `file=${id}\n`);
console.log(`Sent ${basename(zip)} to CurseForge for ${game}: file ${id}.`);
