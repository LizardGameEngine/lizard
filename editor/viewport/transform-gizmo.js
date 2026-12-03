// Canvas adapter for the selected object's Transform. Bend returns both the
// paths to draw and the drag that owns the pointer.
//
// Limits now:
// - The overlay is editor-only and never intercepts DOM pointer events.

import Gizmo from "./transform-gizmo.bend";
import { fitCanvas } from "../../platform/web/loop.js";

function trace(ctx, points) {
  if (points.$ !== "Con") return false;
  ctx.beginPath();
  ctx.moveTo(points.head.x, points.head.y);
  for (let p = points.tail; p.$ === "Con"; p = p.tail) ctx.lineTo(p.head.x, p.head.y);
  return true;
}

export function mountTransformGizmo(sceneCanvas, { target, tool, camera, update, redraw }) {
  const canvas = document.createElement("canvas");
  canvas.className = "transform-gizmo";
  canvas.setAttribute("aria-hidden", "true");
  sceneCanvas.after(canvas);
  const ctx = canvas.getContext("2d");
  fitCanvas(canvas, redraw);
  let active = Gizmo.none();

  const drawing = (mode, place) => Gizmo.drawing(mode, place, camera(), sceneCanvas.clientWidth, sceneCanvas.clientHeight);

  function draw() {
    if (!ctx) return;
    ctx.resetTransform();
    ctx.clearRect(0, 0, canvas.width, canvas.height);
    const selection = target();
    if (selection.$ !== "Some" || !canvas.clientWidth || !canvas.clientHeight) return;
    ctx.setTransform(canvas.width / canvas.clientWidth, 0, 0, canvas.height / canvas.clientHeight, 0, 0);
    ctx.lineCap = "round";
    ctx.lineJoin = "round";
    for (let g = drawing(tool(), selection.value.place).guides; g.$ === "Con"; g = g.tail) {
      const { axis, tone, path, tip } = g.head;
      const color = axis === active ? Gizmo.active_tone() : tone;
      if (trace(ctx, path)) {
        ctx.strokeStyle = Gizmo.outline_tone();
        ctx.lineWidth = Gizmo.outline();
        ctx.stroke();
        ctx.strokeStyle = color;
        ctx.lineWidth = Gizmo.stroke();
        ctx.stroke();
      }
      if (trace(ctx, tip)) {
        ctx.closePath();
        ctx.fillStyle = color;
        ctx.fill();
      }
    }
  }

  function press(x, y) {
    const selection = target();
    if (selection.$ !== "Some") return null;
    const { index, name, place } = selection.value;
    const mode = tool();
    const result = Gizmo.grab(drawing(mode, place), mode, place, x, y);
    if (result.$ !== "Some") return null;
    const drag = result.value;
    active = Gizmo.grabbed_axis(drag);
    redraw();
    return {
      move: (px, py) => update(index, name, mode, Gizmo.moved(drag, px, py)),
      end: () => { active = Gizmo.none(); redraw(); },
    };
  }

  return { draw, press };
}
