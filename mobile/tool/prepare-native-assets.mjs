import {copyFile, mkdir, readFile, stat, writeFile} from 'node:fs/promises';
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
    // The generated binary or vector source is not present yet.
  }

  const encoded = (await readFile(sourcePath, 'utf8')).trim();
  const bytes = Buffer.from(encoded, 'base64');
  if (bytes.length < minimumBytes) {
    throw new Error(`Decoded asset is unexpectedly small: ${outputRelativePath}`);
  }
  await writeFile(outputPath, bytes);
  process.stdout.write(`Prepared ${outputRelativePath} (${bytes.length} bytes)\n`);
}

const assets = [
  ['android/gradle/wrapper/gradle-wrapper.jar.base64', 'android/gradle/wrapper/gradle-wrapper.jar', 10_000],
  ['assets/maxai-dark.png.base64', 'assets/maxai-dark.png', 1_000],
  ['assets/max_home.png.base64', 'assets/max_home.png', 1_000],
  ['assets/add-folder-svgrepo-com.svg.base64', 'assets/add-folder-svgrepo-com.svg', 100],
  ['assets/voice-svgrepo-com.svg.base64', 'assets/voice-svgrepo-com.svg', 100],
  ['assets/send-filled.svg.base64', 'assets/send-filled.svg', 100],
  ['assets/settings-svgrepo-com.svg.base64', 'assets/settings-svgrepo-com.svg', 100],
  ['assets/copy-svgrepo-com.svg.base64', 'assets/copy-svgrepo-com.svg', 100],
  ['assets/download-square-svgrepo-com.svg.base64', 'assets/download-square-svgrepo-com.svg', 100],
  ['assets/code.svg.base64', 'assets/code.svg', 100],
  ['assets/home-outline-rounded.svg.base64', 'assets/home-outline-rounded.svg', 100],
  ['assets/music-library-svgrepo-com.svg.base64', 'assets/music-library-svgrepo-com.svg', 100],
];

for (const [source, output, minimum] of assets) {
  await decodeAsset(source, output, minimum);
}

const iconSource = path.resolve(mobileRoot, '..', 'assets', 'max-ai-icon.png');
await copyFile(iconSource, path.join(mobileRoot, 'assets', 'max-ai-icon.png'));
process.stdout.write('Prepared MAX AI UI logo from assets/max-ai-icon.png\\n');
const iconDirectory = path.join(mobileRoot, 'android/app/src/main/res/drawable-nodpi');
await mkdir(iconDirectory, {recursive: true});
await copyFile(iconSource, path.join(iconDirectory, 'max_ai_icon.png'));
process.stdout.write('Prepared Android launcher logo from assets/max-ai-icon.png\\n');

const orbSource = path.resolve(mobileRoot, '..', 'assets', 'max-orb.webm');
const orbDestination = path.join(mobileRoot, 'assets', 'max-orb.webm');
await mkdir(path.dirname(orbDestination), {recursive: true});
const orbSourceStats = await stat(orbSource);
if (orbSourceStats.size < 100_000) {
  throw new Error('The original MAX orb video asset is missing or unexpectedly small.');
}
await copyFile(orbSource, orbDestination);
process.stdout.write(`Prepared original MAX orb video ( ${orbSourceStats.size} bytes )\\n`);
