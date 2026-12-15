// Runs the lab's TypeScript (src/cli.ts) through the app's own Vite, so it imports app/core as the app builds it.
// From the repository root: node lab/run.mjs <command> [--flags]   (see lab/README.md)
import { createRequire } from "node:module";
import { fileURLToPath, pathToFileURL } from "node:url";

const appDir = fileURLToPath(new URL("../app/", import.meta.url));
const require = createRequire(appDir + "package.json");
const { runnerImport } = await import(pathToFileURL(require.resolve("vite")).href);
const { module } = await runnerImport(fileURLToPath(new URL("./src/cli.ts", import.meta.url)), {
  root: appDir,
  configFile: false,
  logLevel: "error",
  resolve: { alias: { "@core": appDir + "core" } },
});
await module.main(process.argv.slice(2));
