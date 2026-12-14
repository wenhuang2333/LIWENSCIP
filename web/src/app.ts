import { loadLiwenscipEngine, pushScipBytes } from "./wasm_loader";
import { renderSubgraph } from "./graph_canvas";

async function main() {
  const badge = document.getElementById("engine-badge")!;
  const repoStats = document.getElementById("repo-stats")!;
  const fileInput = document.getElementById("scip-file") as HTMLInputElement;
  const fileSearch = document.getElementById("file-search") as HTMLInputElement;
  const fileTree = document.getElementById("file-tree")!;
  const slider = document.getElementById("budget-slider") as HTMLInputElement;
  const budgetVal = document.getElementById("budget-val")!;
  const idfToggle = document.getElementById("idf-toggle") as HTMLInputElement;
  const excludeToggle = document.getElementById("exclude-toggle") as HTMLInputElement;
  const output = document.getElementById("repomap-output")!;
  const mapStats = document.getElementById("map-stats")!;
  const canvas = document.getElementById("graph-canvas") as HTMLCanvasElement;

  const { backend, api } = await loadLiwenscipEngine();
  const handle = api.liwenscip_create();
  badge.textContent = `Engine: ${backend}`;

  let allFiles: string[] = [];
  const selectedFocus = new Set<string>();

  const renderFileList = () => {
    const filter = fileSearch.value.trim().toLowerCase();
    fileTree.innerHTML = "";
    for (const path of allFiles) {
      if (filter && !path.toLowerCase().includes(filter)) continue;
      const label = document.createElement("label");
      label.className = "file-item";
      const cb = document.createElement("input");
      cb.type = "checkbox";
      cb.checked = selectedFocus.has(path);
      cb.addEventListener("change", () => {
        if (cb.checked) selectedFocus.add(path);
        else selectedFocus.delete(path);
        refresh();
      });
      const span = document.createElement("span");
      span.textContent = path;
      label.appendChild(cb);
      label.appendChild(span);
      fileTree.appendChild(label);
    }
  };

  const refresh = () => {
    const maxTokens = Number(slider.value);
    budgetVal.textContent = String(maxTokens);
    const t0 = performance.now();
    const req = JSON.stringify({
      focus_files: Array.from(selectedFocus),
      focus_symbols: [],
      max_tokens: maxTokens,
      enable_idf: idfToggle.checked,
      exclude_focus: excludeToggle.checked,
      show_line_numbers: true,
    });
    const mapRes = JSON.parse(api.liwenscip_repo_map(handle, req));
    const sub = JSON.parse(api.liwenscip_subgraph(handle, req));
    const elapsedMs = (performance.now() - t0).toFixed(2);

    const used = mapRes.used_tokens ?? 0;
    const util = ((used / Math.max(1, maxTokens)) * 100).toFixed(1);
    const ratio = Number(mapRes.compression_ratio ?? 1).toFixed(1);
    mapStats.textContent = `Used: ${used} / ${maxTokens} (${util}%) | Compression: ${ratio}x | Render: ${elapsedMs} ms`;
    output.textContent = mapRes.content ?? "";
    renderSubgraph(canvas, sub.nodes ?? [], sub.edges ?? []);
  };

  const loadBytes = (bytes: Uint8Array) => {
    const t0 = performance.now();
    const res = JSON.parse(pushScipBytes(api, handle, bytes));
    const dt = (performance.now() - t0).toFixed(1);
    if (!res.ok) {
      mapStats.textContent = `Load error: ${res.error}`;
      return;
    }
    allFiles = res.file_tree ?? [];
    selectedFocus.clear();
    if (allFiles.includes("src/ppr/csr.mbt")) selectedFocus.add("src/ppr/csr.mbt");
    else if (allFiles.length > 0) selectedFocus.add(allFiles[0]);
    repoStats.textContent = `Files: ${res.active_files} | Syms: ${res.defined_symbols} | Decode: ${dt} ms`;
    renderFileList();
    refresh();
  };

  fileInput.addEventListener("change", async () => {
    const file = fileInput.files?.[0];
    if (!file) return;
    loadBytes(new Uint8Array(await file.arrayBuffer()));
  });
  fileSearch.addEventListener("input", renderFileList);
  slider.addEventListener("input", refresh);
  idfToggle.addEventListener("change", refresh);
  excludeToggle.addEventListener("change", refresh);

  // Auto-load self-hosted liwenscip preset
  try {
    const resp = await fetch("./presets/liwenscip_self.scip");
    if (resp.ok) {
      loadBytes(new Uint8Array(await resp.arrayBuffer()));
    }
  } catch {
    repoStats.textContent = "Drop a .scip file to inspect";
  }
}

main().catch((err) => {
  console.error(err);
});
