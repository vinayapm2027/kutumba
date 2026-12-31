// Run once on the build machine. The app never looks up a model online.
import { createHash } from 'node:crypto';
import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { dirname } from 'node:path';

const artifacts = [
  ['ocr-libs/tesseract.aar',
    'https://jitpack.io/cz/adaptech/tesseract4android/tesseract4android/4.9.0/tesseract4android-4.9.0.aar',
    'bce5d6413a1a5ae3d7240033fbbc851ba3217d0a08d9769400e17a077f42cb2a'],
  ['src/main/assets/tessdata/eng.traineddata',
    'https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/88169441a5a6de8aa40939d709b3db1ab4270774/eng.traineddata',
    '7d4322bd2a7749724879683fc3912cb542f19906c83bcc1a52132556427170b2'],
  ['src/main/assets/ocr-notices/LICENSE.txt',
    'https://raw.githubusercontent.com/adaptech-cz/Tesseract4Android/4.9.0/LICENSE',
    'c71d239df91726fc519c6eb72d318ec65820627232b2f796219e87dcf35d0ab4'],
  ['src/main/assets/ocr-notices/leptonica.txt',
    'https://raw.githubusercontent.com/adaptech-cz/Tesseract4Android/4.9.0/tesseract4android/src/main/cpp/leptonica/src/leptonica-license.txt',
    '87829abb5bbb00b55a107365da89e9a33f86c4250169e5a1e5588505be7d5806'],
  ['src/main/assets/ocr-notices/libpng.txt',
    'https://raw.githubusercontent.com/adaptech-cz/Tesseract4Android/4.9.0/tesseract4android/src/main/cpp/libpng/src/LICENSE',
    '16d9daaafbf63a31a5bdc91d4600972548fef5aaa1244202393288dbd079c49a'],
  ['src/main/assets/ocr-notices/tesseract.txt',
    'https://raw.githubusercontent.com/adaptech-cz/Tesseract4Android/4.9.0/tesseract4android/src/main/cpp/tesseract/src/LICENSE',
    'cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30'],
  ['src/main/assets/ocr-notices/libjpeg.txt',
    'https://raw.githubusercontent.com/adaptech-cz/Tesseract4Android/4.9.0/tesseract4android/src/main/cpp/libjpeg/src/README',
    '7c25493a9f64fed34d01445467341bda77bc1cdbeccbe33558659ef173fb9ff2'],
];
const hash = b => createHash('sha256').update(b).digest('hex');
for (const [path, url, digest] of artifacts) {
  const file = 'android/app/' + path;
  const existing = await readFile(file).catch(() => null);
  if (!existing || hash(existing) !== digest) {
    if (process.argv.includes('--offline')) throw new Error('Missing or incorrect ' + path);
    const res = await fetch(url, {signal: AbortSignal.timeout(90000)});
    if (!res.ok) throw new Error(path + ' returned ' + res.status);
    const bytes = Buffer.from(await res.arrayBuffer());
    if (hash(bytes) !== digest) throw new Error('Unexpected build dependency ' + path);
    await mkdir(dirname(file), {recursive:true});
    await writeFile(file, bytes);
  }
  console.log('Verified offline OCR dependency ' + path);
}
