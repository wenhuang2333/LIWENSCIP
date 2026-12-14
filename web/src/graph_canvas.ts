export interface SubgraphNode {
  id: number;
  path: string;
  score: number;
  is_focus: boolean;
}

export interface SubgraphEdge {
  src: number;
  dst: number;
  weight: number;
  kind: string;
}

export function renderSubgraph(
  canvas: HTMLCanvasElement,
  nodes: SubgraphNode[],
  edges: SubgraphEdge[],
): void {
  const ctx = canvas.getContext("2d");
  if (!ctx) return;
  ctx.clearRect(0, 0, canvas.width, canvas.height);
  if (nodes.length === 0) return;

  const cx = canvas.width / 2;
  const cy = canvas.height / 2;
  const radius = Math.min(cx, cy) - 48;
  const pos = new Map<number, { x: number; y: number }>();

  nodes.forEach((n, idx) => {
    const angle = (2 * Math.PI * idx) / nodes.length;
    const r = n.is_focus ? 0 : radius;
    pos.set(n.id, { x: cx + r * Math.cos(angle), y: cy + r * Math.sin(angle) });
  });

  ctx.strokeStyle = "rgba(88, 166, 255, 0.45)";
  for (const e of edges) {
    const a = pos.get(e.src);
    const b = pos.get(e.dst);
    if (!a || !b) continue;
    ctx.lineWidth = Math.max(1, Math.min(4, e.weight));
    ctx.beginPath();
    ctx.moveTo(a.x, a.y);
    ctx.lineTo(b.x, b.y);
    ctx.stroke();
  }

  for (const n of nodes) {
    const p = pos.get(n.id)!;
    ctx.fillStyle = n.is_focus ? "#f78166" : "#58a6ff";
    ctx.beginPath();
    ctx.arc(p.x, p.y, n.is_focus ? 10 : 6, 0, Math.PI * 2);
    ctx.fill();
    ctx.fillStyle = "#e6edf3";
    ctx.font = "11px monospace";
    ctx.fillText(n.path.split("/").pop() ?? n.path, p.x + 10, p.y + 4);
  }
}
