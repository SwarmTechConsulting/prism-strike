import * as THREE from "three";

// Procedural canvas textures: no external assets, cheap to build, tintable.
const sources = new Map();
const repeats = new Map();

function build(key, size, draw) {
  if (sources.has(key)) return sources.get(key);
  const canvas = document.createElement("canvas");
  canvas.width = size;
  canvas.height = size;
  const ctx = canvas.getContext("2d");
  draw(ctx, size);
  const texture = new THREE.CanvasTexture(canvas);
  texture.wrapS = THREE.RepeatWrapping;
  texture.wrapT = THREE.RepeatWrapping;
  texture.colorSpace = THREE.SRGBColorSpace;
  texture.anisotropy = 4;
  sources.set(key, texture);
  return texture;
}

const grass = (ctx, s) => {
  ctx.fillStyle = "#8ed86a";
  ctx.fillRect(0, 0, s, s);
  for (let i = 0; i < 3200; i += 1) {
    const x = Math.random() * s;
    const y = Math.random() * s;
    const tone = 120 + Math.random() * 90;
    ctx.fillStyle = `rgba(${Math.round(tone * 0.42)}, ${Math.round(tone)}, ${Math.round(tone * 0.52)}, ${
      0.12 + Math.random() * 0.28
    })`;
    ctx.fillRect(x, y, 1 + Math.random() * 2.5, 1 + Math.random() * 5);
  }
  const petals = ["#ffffff", "#ffe066", "#ff9ec4", "#c4b5fd"];
  for (let i = 0; i < 34; i += 1) {
    ctx.fillStyle = petals[i % petals.length];
    ctx.beginPath();
    ctx.arc(Math.random() * s, Math.random() * s, 1.2 + Math.random() * 1.4, 0, Math.PI * 2);
    ctx.fill();
  }
};

const stone = (ctx, s) => {
  ctx.fillStyle = "#f4f4f6";
  ctx.fillRect(0, 0, s, s);
  for (let i = 0; i < 5200; i += 1) {
    const v = 190 + Math.random() * 60;
    ctx.fillStyle = `rgba(${v}, ${v}, ${Math.min(255, v + 4)}, ${0.08 + Math.random() * 0.22})`;
    ctx.fillRect(Math.random() * s, Math.random() * s, 1 + Math.random() * 3, 1 + Math.random() * 3);
  }
  ctx.strokeStyle = "rgba(120, 120, 140, 0.16)";
  ctx.lineWidth = 2;
  for (let i = 0; i < 5; i += 1) {
    ctx.beginPath();
    ctx.moveTo(Math.random() * s, 0);
    ctx.lineTo(Math.random() * s, s);
    ctx.stroke();
  }
};

const panel = (ctx, s) => {
  ctx.fillStyle = "#fbfbfd";
  ctx.fillRect(0, 0, s, s);
  ctx.strokeStyle = "rgba(96, 96, 118, 0.3)";
  ctx.lineWidth = 7;
  ctx.strokeRect(7, 7, s - 14, s - 14);
  ctx.strokeStyle = "rgba(96, 96, 118, 0.14)";
  ctx.lineWidth = 4;
  ctx.beginPath();
  ctx.moveTo(14, 14);
  ctx.lineTo(s - 14, s - 14);
  ctx.moveTo(s - 14, 14);
  ctx.lineTo(14, s - 14);
  ctx.stroke();
  ctx.fillStyle = "rgba(78, 78, 100, 0.35)";
  [
    [20, 20],
    [s - 20, 20],
    [20, s - 20],
    [s - 20, s - 20],
  ].forEach(([x, y]) => {
    ctx.beginPath();
    ctx.arc(x, y, 5, 0, Math.PI * 2);
    ctx.fill();
  });
};

const tiles = (ctx, s) => {
  ctx.fillStyle = "#fff9ee";
  ctx.fillRect(0, 0, s, s);
  const step = s / 4;
  for (let i = 0; i < 4; i += 1) {
    for (let j = 0; j < 4; j += 1) {
      const v = 246 + Math.floor(Math.random() * 9);
      ctx.fillStyle = `rgb(${v}, ${v - 6}, ${v - 22})`;
      ctx.fillRect(i * step + 3, j * step + 3, step - 6, step - 6);
    }
  }
  ctx.strokeStyle = "rgba(196, 172, 132, 0.4)";
  ctx.lineWidth = 4;
  for (let i = 0; i <= 4; i += 1) {
    ctx.beginPath();
    ctx.moveTo(i * step, 0);
    ctx.lineTo(i * step, s);
    ctx.moveTo(0, i * step);
    ctx.lineTo(s, i * step);
    ctx.stroke();
  }
};

const suit = (ctx, s) => {
  ctx.fillStyle = "#ffffff";
  ctx.fillRect(0, 0, s, s);
  ctx.fillStyle = "rgba(70, 70, 96, 0.2)";
  for (let i = -s; i < s * 2; i += 26) {
    ctx.beginPath();
    ctx.moveTo(i, 0);
    ctx.lineTo(i + 12, 0);
    ctx.lineTo(i + 12 - s, s);
    ctx.lineTo(i - s, s);
    ctx.closePath();
    ctx.fill();
  }
  ctx.strokeStyle = "rgba(40, 40, 60, 0.18)";
  ctx.lineWidth = 3;
  ctx.beginPath();
  ctx.moveTo(0, s * 0.34);
  ctx.lineTo(s, s * 0.34);
  ctx.moveTo(0, s * 0.68);
  ctx.lineTo(s, s * 0.68);
  ctx.stroke();
};

const glow = (ctx, s) => {
  const gradient = ctx.createRadialGradient(s / 2, s / 2, 0, s / 2, s / 2, s / 2);
  gradient.addColorStop(0, "rgba(255,255,255,1)");
  gradient.addColorStop(0.32, "rgba(255,255,255,0.55)");
  gradient.addColorStop(1, "rgba(255,255,255,0)");
  ctx.fillStyle = gradient;
  ctx.fillRect(0, 0, s, s);
};

const pearl = (ctx, s) => {
  const grad = ctx.createLinearGradient(0, 0, s, s);
  grad.addColorStop(0, "#ffffff");
  grad.addColorStop(0.48, "#f6f2ff");
  grad.addColorStop(1, "#fff8f3");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, s, s);
  for (let i = 0; i < 18; i += 1) {
    ctx.strokeStyle = `rgba(${176 + Math.random() * 40}, ${168 + Math.random() * 40}, 255, ${
      0.04 + Math.random() * 0.07
    })`;
    ctx.lineWidth = 1 + Math.random() * 3;
    const x = Math.random() * s;
    ctx.beginPath();
    ctx.moveTo(x, 0);
    ctx.bezierCurveTo(x + 26, s * 0.34, x - 26, s * 0.66, x + 10, s);
    ctx.stroke();
  }
  for (let i = 0; i < 900; i += 1) {
    ctx.fillStyle = `rgba(255,255,255,${0.25 + Math.random() * 0.5})`;
    ctx.fillRect(Math.random() * s, Math.random() * s, 1, 1);
  }
};

const frost = (ctx, s) => {
  const grad = ctx.createLinearGradient(0, 0, 0, s);
  grad.addColorStop(0, "#f7fbff");
  grad.addColorStop(0.5, "#e8f1ff");
  grad.addColorStop(1, "#f3ecff");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, s, s);
  for (let i = 0; i < 10; i += 1) {
    ctx.fillStyle = `rgba(255,255,255,${0.06 + Math.random() * 0.1})`;
    ctx.fillRect((i * s) / 10, 0, s / 26, s);
  }
  ctx.strokeStyle = "rgba(140, 160, 210, 0.28)";
  ctx.lineWidth = 3;
  for (let i = 1; i < 4; i += 1) {
    ctx.beginPath();
    ctx.moveTo(0, (i * s) / 4);
    ctx.lineTo(s, (i * s) / 4);
    ctx.stroke();
  }
  ctx.strokeStyle = "rgba(255,255,255,0.75)";
  ctx.lineWidth = 5;
  ctx.beginPath();
  ctx.moveTo(0, 6);
  ctx.lineTo(s, 6);
  ctx.stroke();
};

const water = (ctx, s) => {
  const grad = ctx.createLinearGradient(0, 0, 0, s);
  grad.addColorStop(0, "#dff4ff");
  grad.addColorStop(0.55, "#cfe9fb");
  grad.addColorStop(1, "#e6f0ff");
  ctx.fillStyle = grad;
  ctx.fillRect(0, 0, s, s);
  for (let i = 0; i < 26; i += 1) {
    ctx.strokeStyle = `rgba(255,255,255,${0.08 + Math.random() * 0.16})`;
    ctx.lineWidth = 1 + Math.random() * 2.5;
    const y = Math.random() * s;
    ctx.beginPath();
    ctx.moveTo(0, y);
    ctx.bezierCurveTo(s * 0.3, y - 10, s * 0.6, y + 12, s, y - 4);
    ctx.stroke();
  }
  for (let i = 0; i < 8; i += 1) {
    ctx.strokeStyle = "rgba(255,255,255,0.22)";
    ctx.lineWidth = 2;
    ctx.beginPath();
    ctx.arc(s * 0.5, s * 0.5, 10 + i * 16, 0, Math.PI * 2);
    ctx.stroke();
  }
};

const terrace = (ctx, s) => {
  ctx.fillStyle = "#fbf8f4";
  ctx.fillRect(0, 0, s, s);
  const step = s / 3;
  for (let i = 0; i < 3; i += 1) {
    for (let j = 0; j < 3; j += 1) {
      const v = 246 + Math.floor(Math.random() * 8);
      ctx.fillStyle = `rgb(${v}, ${v - 4}, ${v - 10})`;
      ctx.fillRect(i * step + 2, j * step + 2, step - 4, step - 4);
    }
  }
  ctx.strokeStyle = "rgba(186, 176, 206, 0.35)";
  ctx.lineWidth = 3;
  for (let i = 0; i <= 3; i += 1) {
    ctx.beginPath();
    ctx.moveTo(i * step, 0);
    ctx.lineTo(i * step, s);
    ctx.moveTo(0, i * step);
    ctx.lineTo(s, i * step);
    ctx.stroke();
  }
  for (let i = 0; i < 700; i += 1) {
    ctx.fillStyle = `rgba(160,150,190,${0.05 + Math.random() * 0.1})`;
    ctx.fillRect(Math.random() * s, Math.random() * s, 1, 1);
  }
};

const PAINTERS = { grass, stone, panel, tiles, suit, glow, pearl, frost, water, terrace };
const SIZES = {
  grass: 256,
  stone: 256,
  panel: 256,
  tiles: 256,
  suit: 128,
  glow: 128,
  pearl: 256,
  frost: 256,
  water: 512,
  terrace: 256,
};

export function surface(kind, repeat = 1) {
  const source = build(kind, SIZES[kind] || 256, PAINTERS[kind] || stone);
  if (repeat === 1) return source;
  const key = `${kind}|${repeat}`;
  if (repeats.has(key)) return repeats.get(key);
  const clone = source.clone();
  clone.needsUpdate = true;
  clone.repeat.set(repeat, repeat);
  repeats.set(key, clone);
  return clone;
}

export function glowTexture() {
  const texture = build("glow", 128, glow);
  texture.wrapS = THREE.ClampToEdgeWrapping;
  texture.wrapT = THREE.ClampToEdgeWrapping;
  return texture;
}