import {readFile, stat, writeFile} from 'node:fs/promises';
import path from 'node:path';
import {fileURLToPath} from 'node:url';

const toolDirectory = path.dirname(fileURLToPath(import.meta.url));
const mobileRoot = path.resolve(toolDirectory, '..');

async function decodeAsset(sourceRelativePath, outputRelativePath, minimumBytes) {
  const sourcePath = path.join(mobileRoot, sourceRelativePath);
  const outputPath = path.join(mobileRoot, outputRelativePath);
  try {
    const current = await stat(outputPath);
    if (current.size >= minimumBytes) return;
  } catch {
    // The generated binary is not present yet.
  }

  const encoded = (await readFile(sourcePath, 'utf8')).trim();
  const bytes = Buffer.from(encoded, 'base64');
  if (bytes.length < minimumBytes) {
    throw new Error(`Decoded asset is unexpectedly small: ${outputRelativePath}`);
  }
  await writeFile(outputPath, bytes);
  process.stdout.write(`Prepared ${outputRelativePath} (${bytes.length} bytes)\\n`);
}

await decodeAsset('android/gradle/wrapper/gradle-wrapper.jar.base64',
  'android/gradle/wrapper/gradle-wrapper.jar', 10_000);
await decodeAsset('assets/max_home.png.base64', 'assets/max_home.png', 1_000);
