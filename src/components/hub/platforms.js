import { useEffect, useState } from "react";

export const REPO = "https://github.com/SwarmTechConsulting/prism-strike";

// Asset names come from the release step in .github/workflows/godot.yml.
export const PLATFORMS = [
  { id: "windows", name: "Windows", file: "PrismStrike-windows.zip", needs: "Windows 10 or 11, 64-bit" },
  { id: "macos", name: "macOS", file: "PrismStrike-macos.zip", needs: "macOS 11 or later, Apple silicon or Intel" },
  { id: "linux", name: "Linux", file: "PrismStrike-linux.zip", needs: "64-bit x86 distro with Vulkan or OpenGL 3.3 drivers" },
];

export const platformOf = (id) => PLATFORMS.find((p) => p.id === id) || PLATFORMS[0];

/** Best guess at the visitor's OS: "windows", "macos", "linux", "mobile", or null before hydration. */
export function detectPlatform() {
  if (typeof navigator === "undefined") return null;
  const hint = (navigator.userAgentData?.platform || "").toLowerCase();
  const ua = (navigator.userAgent || "").toLowerCase();
  if (navigator.userAgentData?.mobile || /android|iphone|ipad|ipod/.test(ua)) return "mobile";
  if (hint.includes("win") || ua.includes("windows")) return "windows";
  if (hint.includes("mac") || ua.includes("mac os")) return "macos";
  if (hint.includes("linux") || ua.includes("linux") || ua.includes("x11")) return "linux";
  return null;
}

export function usePlatform() {
  const [os, setOs] = useState(null);
  useEffect(() => setOs(detectPlatform()), []);
  return os;
}
