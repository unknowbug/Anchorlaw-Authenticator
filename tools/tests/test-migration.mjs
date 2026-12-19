import { encodeBase32, decodeBase32 } from './totp.ts';
import {
  buildMigrationUris, parseMigrationUri, decodeMigrationPayload, encodeMigrationPayload,
  encodeOtpParameters, parseOtpAuthUri, formatOtpAuthUri,
  base64Encode, base64Decode, utf8Encode, utf8Decode, itemLabel, MAX_ITEMS_PER_QR,
} from './migration.ts';

let pass = 0, fail = 0;
const eq = (name, got, want) => { if (JSON.stringify(got) === JSON.stringify(want)) pass++; else { fail++; console.error('FAIL', name, got, want); } };
const throws = (name, fn, msg) => { try { fn(); fail++; console.error('FAIL no throw', name); } catch (e) { if (msg && !String(e.message).includes(msg)) { fail++; console.error('FAIL wrong error', name, e.message, msg); } else pass++; } };

// base64 roundtrip
const bytes = new Uint8Array([0,1,2,3,250,251,252,253,254,255, 65,66,67]);
eq('base64 roundtrip', Array.from(base64Decode(base64Encode(bytes))), Array.from(bytes));
// utf8
for (const s of ['hello', '中文服务', 'café ☕', 'emoji 😀 test']) {
  eq('utf8 ' + s, utf8Decode(utf8Encode(s)), s);
}
// base32
for (let n = 1; n <= 40; n++) {
  const b = new Uint8Array(n); for (let i = 0; i < n; i++) b[i] = (i * 37 + 11) & 255;
  eq('b32 roundtrip ' + n, Array.from(decodeBase32(encodeBase32(b))), Array.from(b));
}

const mk = (i) => ({
  issuer: i % 3 === 0 ? '中文服务' : 'Service' + i,
  account: 'user' + i + '@example.com',
  secret: decodeBase32(encodeBase32(new Uint8Array([i, i + 1, i + 2, i + 3, i + 4, i + 5, i + 6, i + 7, i + 8, i + 9]))),
  algorithm: i % 3 === 0 ? 'SHA256' : i % 3 === 1 ? 'SHA1' : 'SHA512',
  digits: i % 2 === 0 ? 6 : 8,
});
const items = Array.from({ length: 23 }, (_, i) => mk(i));
const uris = buildMigrationUris(items, 0x12345678);
eq('batch count', uris.length, Math.ceil(23 / MAX_ITEMS_PER_QR));
eq('batch count 2', uris.length, 3);
const collected = [];
for (let i = 0; i < uris.length; i++) {
  const d = parseMigrationUri(uris[i]);
  eq('batch meta ' + i, [d.batchSize, d.batchIndex, d.batchId], [3, i, 0x12345678]);
  eq('skipped none ' + i, d.skipped, []);
  collected.push(...d.items);
}
eq('collected count', collected.length, 23);
eq('roundtrip item0', [collected[0].issuer, collected[0].account, collected[0].algorithm, collected[0].digits, Array.from(collected[0].secret)], [items[0].issuer, items[0].account, items[0].algorithm, items[0].digits, Array.from(items[0].secret)]);
eq('roundtrip item22', [collected[22].issuer, collected[22].account, collected[22].algorithm, collected[22].digits], [items[22].issuer, items[22].account, items[22].algorithm, items[22].digits]);

// skipped entries (HOTP, unsupported digits) via manual payload
function varint(v) { const o = []; while (v >= 0x80) { o.push((v & 0x7f) | 0x80); v = Math.floor(v / 128); } o.push(v); return o; }
function fieldBytes(field, b) { return [...varint(field * 8 + 2), ...varint(b.length), ...b]; }
function fieldVarint(field, v) { return [...varint(field * 8), ...varint(v)]; }
const hotp = encodeOtpParameters(items[0], { type: 1 });
const badDigits = encodeOtpParameters(items[1], { digitsCode: 3 });
const okItem = encodeOtpParameters(items[2]);
const payload = new Uint8Array([
  ...fieldBytes(1, hotp), ...fieldBytes(1, badDigits), ...fieldBytes(1, okItem),
  ...fieldVarint(2, 1), ...fieldVarint(3, 1), ...fieldVarint(4, 0), ...fieldVarint(5, 7),
]);
const dec = decodeMigrationPayload(payload);
eq('skip valid count', dec.items.length, 1);
eq('skip reasons', dec.skipped, [{ reason: 'HOTP', count: 1 }, { reason: 'UNSUPPORTED_DIGITS', count: 1 }]);

// errors
throws('wrong scheme', () => parseMigrationUri('otpauth://totp/x'), 'INVALID_URI');
throws('bad base64', () => parseMigrationUri('otpauth-migration://offline?data=@@@'), 'INVALID_BASE64');
const badBatch = encodeMigrationPayload([items[0]], 1, 1, 9);
throws('bad batch index', () => decodeMigrationPayload(badBatch), 'INVALID_BATCH');
throws('version reject', () => decodeMigrationPayload(new Uint8Array([...fieldVarint(2, 2), ...fieldVarint(3, 1), ...fieldVarint(4, 0)])), 'UNSUPPORTED_VERSION');
throws('too large', () => decodeMigrationPayload(new Uint8Array(70000)), 'PAYLOAD_TOO_LARGE');

// otpauth single
const good = 'otpauth://totp/GitHub:me%40x.com?secret=JBSWY3DPEHPK3PXP&issuer=GitHub&algorithm=SHA256&digits=8&period=60';
const p = parseOtpAuthUri(good);
eq('otpauth parse', [p.issuer, p.account, p.secret, p.algorithm, p.digits, p.period], ['GitHub', 'me@x.com', 'JBSWY3DPEHPK3PXP', 'SHA256', 8, 60]);
const p2 = parseOtpAuthUri('otpauth://totp/Acct:user?secret=JBSWY3DPEHPK3PXP&issuer=ParamIssuer');
eq('issuer param priority', p2.issuer, 'ParamIssuer');
eq('issuer param account', p2.account, 'user');
eq('defaults', [parseOtpAuthUri('otpauth://totp/x?secret=JBSWY3DPEHPK3PXP').algorithm, parseOtpAuthUri('otpauth://totp/x?secret=JBSWY3DPEHPK3PXP').digits, parseOtpAuthUri('otpauth://totp/x?secret=JBSWY3DPEHPK3PXP').period], ['SHA1', 6, 30]);
throws('hotp reject', () => parseOtpAuthUri('otpauth://hotp/x?secret=JBSWY3DPEHPK3PXP'), 'UNSUPPORTED_TYPE');
throws('7 digits', () => parseOtpAuthUri('otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&digits=7'), 'UNSUPPORTED_7_DIGITS');
throws('period out', () => parseOtpAuthUri('otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&period=121'), 'INVALID_PERIOD');
throws('dup param', () => parseOtpAuthUri('otpauth://totp/x?secret=JBSWY3DPEHPK3PXP&secret=JBSWY3DPEHPK3PXP'), 'DUPLICATE_PARAM');
throws('missing secret', () => parseOtpAuthUri('otpauth://totp/x?issuer=a'), 'MISSING_SECRET');
const fmt = formatOtpAuthUri(p, decodeBase32(p.secret));
eq('format roundtrip', parseOtpAuthUri(fmt), p);
eq('label', itemLabel('GitHub', 'me@x.com'), 'GitHub:me@x.com');
eq('label account only', itemLabel('', 'me'), 'me');
eq('label issuer only', itemLabel('GitHub', ''), 'GitHub');

// S-14 additions: singular first-wins, unexpected params, overlong skipped
import { buildMigrationUrisWithStats } from './migration.ts';
throws('extra param', () => parseMigrationUri('otpauth-migration://offline?data=AAAA&x=1'), 'UNEXPECTED_PARAM');
{
  const dupSingleton = new Uint8Array([
    ...fieldBytes(1, encodeOtpParameters(items[0])),
    ...fieldVarint(2, 1), ...fieldVarint(2, 9),
    ...fieldVarint(3, 1), ...fieldVarint(4, 0),
  ]);
  const d2 = decodeMigrationPayload(dupSingleton);
  eq('first version wins', d2.batchSize, 1);
}
{
  const longItem = { ...items[0], issuer: 'x'.repeat(400) };
  const r = buildMigrationUrisWithStats([items[0], longItem], 1);
  eq('overlong skipped', r.skipped, 1);
  eq('valid kept', r.uris.length, 1);
}
console.log(`Migration S-14 tests: done`);

console.log(`Migration tests: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
