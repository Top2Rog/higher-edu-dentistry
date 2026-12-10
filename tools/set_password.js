// Sets a new password for any account by its username, including the
// manager's. Run it from a computer signed in to the Firebase CLI with an
// owner account of the project (`firebase login`):
//
//   node tools/set_password.js <project-id> <username> <new-password>
//
// Add --emulator to run it against the local emulators instead.
const path = require('path');
const os = require('os');
const fs = require('fs');
const { execSync } = require('child_process');

const args = process.argv.slice(2).filter((a) => a !== '--emulator');
const emulator = process.argv.includes('--emulator');
const [project, username, password] = args;
if (!project || !username || !password || password.length < 6) {
  console.error('Usage: node tools/set_password.js <project-id> <username> <new-password (6+ chars)> [--emulator]');
  process.exit(1);
}

async function accessToken() {
  if (emulator) return 'owner';
  const root = execSync('npm root -g').toString().trim();
  const auth = require(path.join(root, 'firebase-tools/lib/auth.js'));
  const cfg = JSON.parse(
    fs.readFileSync(path.join(os.homedir(), '.config/configstore/firebase-tools.json'), 'utf8'));
  const tok = await auth.getAccessToken(cfg.tokens.refresh_token, [
    'https://www.googleapis.com/auth/cloud-platform',
  ]);
  return tok.access_token;
}

(async () => {
  const token = await accessToken();
  const headers = { Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' };
  const firestore = emulator ? 'http://localhost:8080' : 'https://firestore.googleapis.com';
  const identity = emulator
    ? 'http://localhost:9099/identitytoolkit.googleapis.com'
    : 'https://identitytoolkit.googleapis.com';

  const name = username.trim().toLowerCase();
  const doc = await fetch(
    `${firestore}/v1/projects/${project}/databases/(default)/documents/usernames/${name}`, { headers });
  if (!doc.ok) throw new Error(`Username "${name}" not found (${doc.status}).`);
  const uid = (await doc.json()).fields.uid.stringValue;

  const res = await fetch(`${identity}/v1/projects/${project}/accounts:update`, {
    method: 'POST',
    headers,
    body: JSON.stringify({ localId: uid, password }),
  });
  if (!res.ok) throw new Error(`Could not set the password: ${await res.text()}`);
  console.log(`Password updated for "${name}".`);
})().catch((e) => {
  console.error(e.message);
  process.exit(1);
});
