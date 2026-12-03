import { defineConfig } from 'vite';
export default defineConfig({
  base: './duo/',
  publicDir: false,
  build: {
    outDir: 'dist-lib',
    emptyOutDir: true,
    lib: { entry: 'src/triage.ts', formats: ['es'], fileName: () => 'duo.js' },
    rollupOptions: { output: { inlineDynamicImports: true } },
  },
});
