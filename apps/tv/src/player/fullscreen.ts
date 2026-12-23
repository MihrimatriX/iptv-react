import { useSyncExternalStore } from "react";
import { isTv, platform } from "../platform";

// Window (Tauri) or page (browser) full screen. TV apps always fill the screen.

let current = false;
const listeners = new Set<() => void>();

function publish(next: boolean) {
  if (next === current) return;
  current = next;
  listeners.forEach((listener) => listener());
}

const tauriWindow = async () => (await import("@tauri-apps/api/window")).getCurrentWindow();

if (platform === "browser") {
  document.addEventListener("fullscreenchange", () => publish(!!document.fullscreenElement));
} else if (platform === "tauri") {
  // The macOS green button changes it behind our back; every change resizes the window.
  window.addEventListener("resize", () => {
    tauriWindow()
      .then((w) => w.isFullscreen())
      .then(publish, () => undefined);
  });
}

// The browser fires fullscreenchange a frame after the switch, so `current` is
// briefly stale there and a quick second toggle would go the wrong way.
export const isFullscreen = () => (platform === "browser" ? !!document.fullscreenElement : current);

export async function toggleFullscreen() {
  if (isTv) return;
  const next = !isFullscreen();
  try {
    if (platform === "tauri") {
      await (await tauriWindow()).setFullscreen(next);
      publish(next);
    } else if (next) {
      await document.documentElement.requestFullscreen();
    } else {
      await document.exitFullscreen();
    }
  } catch (error) {
    console.warn("[fullscreen]", error);
  }
}

export const useFullscreen = () =>
  useSyncExternalStore((listener) => {
    listeners.add(listener);
    return () => listeners.delete(listener);
  }, isFullscreen);
