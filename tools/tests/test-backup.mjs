import { bodyAad, wrappedDekAad, recoveryWrappedAad, verifierAad, itemAad, validateBackupPayload, validateContainer, parseBackupPayload } from './backup.ts';

let pass = 0, fail = 0;
const eq = (n, g, w) => { if (JSON.stringify(g) === JSON.stringify(w)) pass++; else { fail++; console.error('FAIL', n, g, w); } };
const throws = (n, fn, msg) => { try { fn(); fail++; console.error('FAIL no throw', n); } catch (e) { if (msg && !e.message.includes(msg)) { fail++; console.error('FAIL wrong', n, e.message); } else pass++; } };

const vid = 'v-123';
eq('body aad L1', bodyAad('L1', vid, 'AAAA'), 'anchorlaw-auth|backup|2|L1|v-123|body|AAAA');
eq('body aad L2', bodyAad('L2', vid, 'AAAA'), 'anchorlaw-auth|backup|2|L2|v-123|body|AAAA');
const kdf = { id: 'pbkdf2-sha256', salt: 'AAAA', iter: 600000 };
eq('wrapped aad', wrappedDekAad(vid, kdf), 'anchorlaw-auth|backup|2|L2|v-123|l2-dek|pbkdf2-sha256|AAAA|600000');
eq('recovery aad', recoveryWrappedAad(vid, kdf), 'anchorlaw-auth|backup|2|L2|v-123|l2-recovery|pbkdf2-sha256|AAAA|600000');
eq('verifier aad', verifierAad(vid), 'anchorlaw-auth|backup|2|L2|v-123|l2-verifier');
eq('item aad', itemAad(vid, 'i1'), 'anchorlaw-auth|item|2|v-123|i1');

const goodItem = { id: 'i1', issuer: 'GitHub', account: 'me@x.com', secret: 'JBSWY3DPEHPK3PXP', algorithm: 'SHA1', digits: 6, period: 30, sort_order: 0, created_at: 1, updated_at: 1 };
const payload = { format: 2, vault_id: 'v1', exported_at: 1, device_id: 'd1', items: [goodItem] };
eq('validate payload ok', validateBackupPayload(payload).items.length, 1);
throws('bad digits', () => validateBackupPayload({ ...payload, items: [{ ...goodItem, digits: 7 }] }), 'INVALID_DIGITS');
throws('bad period', () => validateBackupPayload({ ...payload, items: [{ ...goodItem, period: 121 }] }), 'INVALID_PERIOD');
throws('bad secret', () => validateBackupPayload({ ...payload, items: [{ ...goodItem, secret: 'abc1' }] }), 'INVALID_SECRET');
throws('format', () => validateBackupPayload({ ...payload, format: 3 }), 'UNSUPPORTED_FORMAT');
throws('too many', () => validateBackupPayload({ ...payload, items: new Array(2001).fill(goodItem) }), 'TOO_MANY_ITEMS');
throws('json', () => parseBackupPayload('{bad'), 'INVALID_JSON');

const b64n = Buffer.alloc(12, 1).toString('base64');
const b64t = Buffer.alloc(16, 2).toString('base64');
const box = { nonce: b64n, ct: 'AAAA', tag: b64t };
const kdfB64 = { id: 'pbkdf2-sha256', salt: Buffer.alloc(16, 3).toString('base64'), iter: 600000 };
const container = {
  format: 2, tier: 'L2', vault_id: 'v1',
  body: { alg: 'AES-256-GCM', hkdf: 'HKDF-SHA256', salt: kdfB64.salt, ...box },
  l2: { kdf: kdfB64, wrapped_dek: box, verifier: box, recovery_kdf: kdfB64, recovery_wrapped: box },
  meta: { updated_at: 1, item_count: 1, device_id: 'd' },
};
eq('container ok', validateContainer(container).tier, 'L2');
throws('container l2 missing', () => validateContainer({ ...container, l2: undefined }), 'INVALID_L2');
throws('kdf iter low', () => validateContainer({ ...container, l2: { ...container.l2, kdf: { ...kdfB64, iter: 1000 } } }), 'INVALID_KDF_ITER');
throws('nonce len', () => validateContainer({ ...container, body: { ...container.body, nonce: b64t } }), 'INVALID_NONCE');

console.log(`Backup format tests: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
