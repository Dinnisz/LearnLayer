import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import react from "@vitejs/plugin-react";
import { defineConfig, type Plugin } from "vite";

const here = (path: string) => fileURLToPath(new URL(path, import.meta.url));

/** pdf.js's picture decoders, served as `/pdfjs/<name>`: its worker loads them by name when a page needs one. */
const pdfDecoders = (): Plugin => {
  const names = ["openjpeg_nowasm_fallback.js", "jbig2_nowasm_fallback.js"];
  const source = (name: string) => readFileSync(here(`./node_modules/pdfjs-dist/wasm/${name}`));
  return {
    name: "pdf-decoders",
    configureServer(server) {
      server.middlewares.use((request, response, next) => {
        const name = names.find((each) => request.url?.split("?")[0] === `/pdfjs/${each}`);
        if (!name) return next();
        response.setHeader("Content-Type", "text/javascript");
        response.end(source(name));
      });
    },
    generateBundle() {
      for (const name of names) this.emitFile({ type: "asset", fileName: `pdfjs/${name}`, source: source(name) });
    },
  };
};

// The web interface lives in ui/. `dist/` is kept for the installer, so the bundle goes to dist-ui/.
export default defineConfig({
  root: here("./ui"),
  plugins: [react(), pdfDecoders()],
  resolve: { alias: { "@core": here("./core") } },
  clearScreen: false,
  server: { port: 1420, strictPort: true, watch: { ignored: ["**/src-tauri/**", "**/referencia-mac/**"] } },
  build: {
    outDir: here("./dist-ui"),
    emptyOutDir: true,
    target: "chrome120",
    rollupOptions: {
      input: {
        main: here("./ui/index.html"),
        pill: here("./ui/pill.html"),
        reader: here("./ui/reader.html"),
        overlay: here("./ui/overlay.html"),
      },
    },
  },
});
