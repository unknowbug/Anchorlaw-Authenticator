import { createHmac } from 'node:crypto';
import { generateTotp, decodeBase32, truncate, counterBytes, remainingSeconds, remainingRatio } from '../app/entry/src/main/ets/core/totp.ts';

const hmac = (alg, key, msg) => {
  const a = alg === 'SHA1' ? 'sha1' : alg === 'SHA256' ? 'sha256' : 'sha512';
  return createHmac(a, Buffer.from(key)).update(Buffer.from(msg)).digest();
};

const vectors = [
  [59, '94287082', '46119246', '90693936'],
  [1111111109, '07081804', '68084774', '25091201'],
  [1111111111, '14050471', '67062674', '99943326'],
  [1234567890, '89005924', '91819424', '93441116'],
  [2000000000, '69279037', '90698825', '38618901'],
  [20000000000, '65353130', '77737706', '47863826'],
];
const secrets = {
  SHA1: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQ', // "12345678901234567890"
  SHA256: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZA====', // 32 bytes
  SHA512: 'GEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNBVGY3TQOJQGEZDGNA=', // 64 bytes
};
let pass = 0, fail = 0;
const eq = (name, got, want) => { if (got === want) pass++; else { fail++; console.error('FAIL', name, got, want); } };

// RFC secret byte checks
eq('secret SHA1 length', decodeBase32(secrets.SHA1).length, 20);
eq('secret SHA256 length', decodeBase32(secrets.SHA256).length, 32);
eq('secret SHA512 length', decodeBase32(secrets.SHA512).length, 64);

for (const [t, v1, v256, v512] of vectors) {
  for (const [alg, want] of [['SHA1', v1], ['SHA256', v256], ['SHA512', v512]]) {
    const code = await generateTotp({ secret: secrets[alg], algorithm: alg, digits: 8, period: 30 }, t * 1000, hmac);
    eq(`${alg}@${t}`, code, want);
    // 6 位 = 8 位数末 6 位
    const code6 = await generateTotp({ secret: secrets[alg], algorithm: alg, digits: 6, period: 30 }, t * 1000, hmac);
    eq(`${alg}@${t} 6-digit`, code6, want.slice(-6));
  }
}

// counter bytes big-endian
eq('counter bytes', Buffer.from(counterBytes(0x0102030405)).toString('hex'), '0000000102030405');
// remaining
eq('remaining@59', remainingSeconds(30, 59000), 1);
eq('remaining@60', remainingSeconds(30, 60000), 30);
eq('ratio@60', remainingRatio(30, 60000), 1);
// invalid inputs
const throws = async (name, fn) => { try { await fn(); fail++; console.error('FAIL (no throw)', name); } catch { pass++; } };
await throws('digits 7', () => generateTotp({ secret: secrets.SHA1, algorithm: 'SHA1', digits: 7, period: 30 }, 0, hmac));
await throws('period 121', () => generateTotp({ secret: secrets.SHA1, algorithm: 'SHA1', digits: 6, period: 121 }, 0, hmac));
await throws('bad base32', () => decodeBase32('ABC1'));
await throws('empty secret', () => decodeBase32('  '));

console.log(`TOTP tests: ${pass} passed, ${fail} failed`);
process.exit(fail ? 1 : 0);
