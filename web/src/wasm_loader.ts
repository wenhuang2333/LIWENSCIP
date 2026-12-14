export interface LiwenscipExports {
  liwenscip_create(): number;
  liwenscip_destroy(handle: number): void;
  liwenscip_scip_begin(handle: number, totalBytes: number): void;
  liwenscip_scip_push_chunk(handle: number, latin1Chunk: string): number;
  liwenscip_scip_finish(handle: number): string;
  liwenscip_register_source(handle: number, path: string, text: string): boolean;
  liwenscip_repo_map(handle: number, reqJson: string): string;
  liwenscip_subgraph(handle: number, reqJson: string): string;
  liwenscip_refs(handle: number, query: string, mode: string, depth: number): string;
}

// Minimal Wasm-GC capability probe module
const WASM_GC_PROBE = new Uint8Array([
  0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00,
  0x01, 0x05, 0x01, 0x5f, 0x00, 0x60, 0x00, 0x00,
]);

export async function loadLiwenscipEngine(): Promise<{
  backend: "wasm-gc" | "js";
  api: LiwenscipExports;
}> {
  if (typeof WebAssembly !== "undefined" && WebAssembly.validate(WASM_GC_PROBE)) {
    try {
      const resp = await fetch("./wasm/liwenscip.wasm");
      if (resp.ok) {
        const bytes = await resp.arrayBuffer();
        type InstantiateWithBuiltins = (
          bytes: ArrayBuffer,
          imports: Record<string, unknown>,
          compileOptions: { builtins: string[]; importedStringConstants: string },
        ) => Promise<{ instance: WebAssembly.Instance }>;
        const instantiate = WebAssembly.instantiate as unknown as InstantiateWithBuiltins;
        const { instance } = await instantiate(bytes, {}, {
          builtins: ["js-string"],
          importedStringConstants: "_",
        });
        return {
          backend: "wasm-gc",
          api: instance.exports as unknown as LiwenscipExports,
        };
      }
    } catch {
      // Fall through to JS ESM fallback
    }
  }
  const fallbackUrl = "./wasm/liwenscip.fallback.js";
  const mod = await import(/* @vite-ignore */ fallbackUrl);
  return { backend: "js", api: mod as unknown as LiwenscipExports };
}

export function pushScipBytes(
  api: LiwenscipExports,
  handle: number,
  bytes: Uint8Array,
): string {
  api.liwenscip_scip_begin(handle, bytes.length);
  const chunkSize = 65536;
  for (let off = 0; off < bytes.length; off += chunkSize) {
    const slice = bytes.subarray(off, Math.min(bytes.length, off + chunkSize));
    let s = "";
    for (let i = 0; i < slice.length; i++) {
      s += String.fromCharCode(slice[i]);
    }
    api.liwenscip_scip_push_chunk(handle, s);
  }
  return api.liwenscip_scip_finish(handle);
}
