import { useCallback, useEffect, useRef, useState, type ReactNode } from "react";
import { epgProgress, nowAndNext } from "@iptv/core";
import { useSession } from "../data/session";
import { useNow, useShortEpg } from "../data/hooks";
import { Layer, useKeys } from "../keys";
import { Artwork } from "../components/Artwork";
import { ProgressBar } from "../components/Feedback";
import { Icon } from "../components/icons";
import { clock, duration as formatDuration } from "../format";
import { attach, type EngineHandle } from "./engine";
import { usePlayer } from "./PlayerContext";
import { getResume, setResume } from "./resume";
import { ControlButton, Controls, Slider } from "./Controls";
import { isFullscreen, toggleFullscreen } from "./fullscreen";
import { canOpenExternal, isTv, openExternal } from "../platform";
import { load, save } from "../storage";

type Status = "loading" | "playing" | "paused" | "buffering" | "reconnecting" | "error";

const MAX_RECONNECTS = 5;
const STALL_RELOAD_MS = 15_000;
const OVERLAY_MS = 5_000;
/** A second click within this time is a double click (full screen), not a pause. */
const DOUBLE_CLICK_MS = 220;

/**
 * The single <video> of the app. It sits above every screen and is either laid
 * over the preview slot, full screen, or gone; moving between preview and full
 * screen never reloads the stream.
 */
export function Player() {
  const player = usePlayer();
  const { item, mode, previewRect } = player;
  const { settings, source, favorites, toggleFavorite } = useSession();
  const videoRef = useRef<HTMLVideoElement>(null);
  const engineRef = useRef<EngineHandle | null>(null);
  const [status, setStatus] = useState<Status>("loading");
  const [time, setTime] = useState({ current: 0, total: 0 });
  const [overlay, setOverlay] = useState(true);
  const [toast, setToast] = useState<string | null>(null);
  const [seekTarget, setSeekTarget] = useState<number | null>(null);
  const [sound, setSound] = useState(() => load("volume", { level: 1, muted: false }));
  // Retry counter scoped to the current item, so a new item always starts at 0.
  const [retry, setRetry] = useState({ key: "", n: 0 });
  const attempt = item && retry.key === item.key ? retry.n : 0;
  const itemKey = useRef("");
  itemKey.current = item?.key ?? "";
  const bump = useCallback(
    () => setRetry((r) => ({ key: itemKey.current, n: (r.key === itemKey.current ? r.n : 0) + 1 })),
    []
  );
  const reconnects = useRef(0);
  const overlayTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const seekTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const clickTimer = useRef<ReturnType<typeof setTimeout>>(undefined);
  const live = item?.kind === "live";
  const full = mode === "full";

  const flash = useCallback((ms = OVERLAY_MS) => {
    setOverlay(true);
    clearTimeout(overlayTimer.current);
    overlayTimer.current = setTimeout(() => {
      if (videoRef.current && !videoRef.current.paused) setOverlay(false);
    }, ms);
  }, []);

  const say = useCallback((message: string) => {
    setToast(message);
    setTimeout(() => setToast((current) => (current === message ? null : current)), 3000);
  }, []);

  const savePosition = useCallback(() => {
    const video = videoRef.current;
    if (!video || !item || item.kind === "live" || !Number.isFinite(video.duration)) return;
    setResume(item.key, video.currentTime, video.duration);
  }, [item]);

  // (Re)load whenever the item, the engine setting or a retry changes.
  useEffect(() => {
    const video = videoRef.current;
    if (!video || !item) return;
    let cancelled = false;
    let retryTimer: ReturnType<typeof setTimeout> | undefined;
    if (attempt === 0) reconnects.current = 0;
    setStatus(attempt ? "reconnecting" : "loading");
    setTime({ current: 0, total: 0 });

    const retry = (reason: string) => {
      if (cancelled) return;
      engineRef.current?.destroy();
      engineRef.current = null;
      if (!live || reconnects.current >= MAX_RECONNECTS) {
        console.warn("[player] giving up:", reason);
        setStatus("error");
        return;
      }
      const wait = Math.min(1000 * 2 ** reconnects.current, 10_000);
      reconnects.current += 1;
      setStatus("reconnecting");
      retryTimer = setTimeout(() => !cancelled && bump(), wait);
    };

    attach(video, item.url, live, settings.engine, {
      onReady: () => {
        if (cancelled) return;
        const resumeAt = item.kind !== "live" && attempt === 0 ? getResume(item.key) : null;
        if (resumeAt) {
          video.currentTime = resumeAt;
          say(`Kaldığın yerden devam: ${formatDuration(resumeAt)}`);
        }
        video.play().catch(() => {
          // Autoplay with sound refused (desktop browsers): retry muted.
          video.muted = true;
          if (!isTv) setSound((current) => ({ ...current, muted: true }));
          video.play().catch(() => undefined);
        });
      },
      onFatal: retry,
    }).then(
      (engine) => {
        if (cancelled) engine.destroy();
        else engineRef.current = engine;
      },
      (error: unknown) => retry(String(error))
    );

    // Watchdog: a live stream can freeze without any error event.
    let lastTime = -1;
    let lastProgress = Date.now();
    let nudged = false;
    const watchdog = live
      ? setInterval(() => {
          if (video.paused || document.hidden) {
            lastProgress = Date.now();
            return;
          }
          if (video.currentTime !== lastTime) {
            lastTime = video.currentTime;
            lastProgress = Date.now();
            nudged = false;
            reconnects.current = 0;
            return;
          }
          const stalled = Date.now() - lastProgress;
          if (stalled > STALL_RELOAD_MS) retry("stalled");
          else if (stalled > STALL_RELOAD_MS / 2 && !nudged) {
            nudged = true;
            engineRef.current?.nudge();
          }
        }, 2000)
      : undefined;

    return () => {
      cancelled = true;
      clearTimeout(retryTimer);
      clearInterval(watchdog);
      engineRef.current?.destroy();
      engineRef.current = null;
    };
  }, [item, attempt, live, settings.engine, say, bump]);

  // New item: fresh overlay, no pending seek.
  useEffect(() => {
    setSeekTarget(null);
    if (item) flash();
  }, [item, flash]);

  // TVs own their volume; on desktop it is ours to keep between sessions.
  const hasItem = !!item;
  useEffect(() => {
    const video = videoRef.current;
    if (isTv || !video) return;
    video.volume = sound.level;
    video.muted = sound.muted;
  }, [sound, hasItem]);

  const changeSound = (next: { level: number; muted: boolean }) => {
    setSound(next);
    save("volume", next);
    flash();
  };

  // Video element events → status.
  useEffect(() => {
    const video = videoRef.current;
    if (!video) return;
    const update = () => setTime({ current: video.currentTime, total: Number.isFinite(video.duration) ? video.duration : 0 });
    const handlers: Record<string, () => void> = {
      playing: () => setStatus("playing"),
      pause: () => {
        setStatus((s) => (s === "error" ? s : "paused"));
        setOverlay(true);
      },
      waiting: () => setStatus((s) => (s === "playing" ? "buffering" : s)),
      timeupdate: update,
      durationchange: update,
      ended: () => {
        if (!item || item.kind === "live") return;
        setResume(item.key, 0, 1);
        if (item.kind === "episode" && player.step(1)) say("Sonraki bölüm");
        else player.stop();
      },
    };
    for (const name of Object.keys(handlers)) video.addEventListener(name, handlers[name]);
    return () => {
      for (const name of Object.keys(handlers)) video.removeEventListener(name, handlers[name]);
    };
  }, [item, player, say]);

  // Save VOD position every 10 s and when leaving.
  useEffect(() => {
    if (!item || item.kind === "live") return;
    const timer = setInterval(savePosition, 10_000);
    return () => {
      clearInterval(timer);
      savePosition();
    };
  }, [item, savePosition]);

  // TV multitasking: release the decoder, resume after. Desktop keeps playing:
  // there "hidden" also means another window covers this one.
  useEffect(() => {
    if (!isTv) return;
    const onVisibility = () => {
      const video = videoRef.current;
      if (!video || !item) return;
      if (document.hidden) {
        savePosition();
        video.pause();
      } else if (live) {
        bump();
      } else {
        video.play().catch(() => undefined);
      }
    };
    document.addEventListener("visibilitychange", onVisibility);
    return () => document.removeEventListener("visibilitychange", onVisibility);
  }, [item, live, savePosition, bump]);

  const stepVolume = (delta: number) => changeSound({ level: Math.min(1, Math.max(0, sound.level + delta)), muted: false });

  const togglePlay = () => {
    const video = videoRef.current;
    if (!video) return;
    if (video.paused) video.play().catch(() => undefined);
    else video.pause();
    flash();
  };

  const seekTo = (position: number, waitMs: number) => {
    const video = videoRef.current;
    if (!video || live || !Number.isFinite(video.duration)) return;
    const target = Math.max(0, Math.min(video.duration - 1, position));
    setSeekTarget(target);
    flash();
    clearTimeout(seekTimer.current);
    seekTimer.current = setTimeout(() => {
      video.currentTime = target;
      setSeekTarget(null);
    }, waitMs);
  };
  // Presses accumulate into one seek; TVs re-buffer on every seek.
  const seekBy = (seconds: number) => seekTo((seekTarget ?? videoRef.current?.currentTime ?? 0) + seconds, isTv ? 700 : 300);

  const reload = () => {
    reconnects.current = 0;
    bump();
  };

  const leave = () => {
    if (live) player.setMode("preview");
    else {
      savePosition();
      player.stop();
    }
  };

  const playExternally = () => {
    if (!item) return;
    openExternal(item.url).then(
      () => {
        // Many accounts allow one connection; free ours for the other player.
        savePosition();
        player.stop();
      },
      (error: unknown) => say(String(error))
    );
  };

  useKeys(
    (action, event) => {
      if (!item) return false;
      if (status === "error" && action === "ok") return reload(), true;
      switch (action) {
        case "back":
          // Esc leaves full screen first, as in every desktop player.
          if (event?.key === "Escape" && isFullscreen()) void toggleFullscreen();
          else leave();
          return true;
        case "stop":
          leave();
          return true;
        case "mute":
          changeSound({ ...sound, muted: !sound.muted });
          return true;
        case "volUp":
        case "volDown":
          stepVolume(action === "volUp" ? 0.05 : -0.05);
          return true;
        case "ok":
          if (live) {
            if (overlay) setOverlay(false);
            else flash();
          } else togglePlay();
          return true;
        case "playPause":
        case "play":
        case "pause":
          togglePlay();
          return true;
        case "up":
        case "chUp":
          if (live && player.step(-1)) flash();
          else flash();
          return true;
        case "down":
        case "chDown":
          if (live && player.step(1)) flash();
          else flash();
          return true;
        case "left":
          seekBy(-10);
          return true;
        case "right":
          seekBy(10);
          return true;
        case "rw":
          seekBy(-30);
          return true;
        case "ff":
          seekBy(30);
          return true;
        case "info":
          flash(10_000);
          return true;
        case "red":
          if (live && item.channel) {
            const wasFavorite = favorites.live.includes(item.channel.id);
            toggleFavorite("live", item.channel.id);
            say(wasFavorite ? "Favorilerden çıkarıldı" : "Favorilere eklendi");
          }
          return true;
        default:
          return true; // full-screen player swallows everything else
      }
    },
    Layer.player,
    full
  );

  if (!item) return null;

  const style =
    mode === "preview" && previewRect
      ? { left: previewRect.left, top: previewRect.top, width: previewRect.width, height: previewRect.height }
      : undefined;
  const hidden = mode === "hidden" || (mode === "preview" && !previewRect);
  const showOverlay = full && (overlay || status !== "playing" || seekTarget != null);
  const pointer = full && !isTv;
  const controls = pointer && status !== "error" && (
    <Controls
      live={live}
      playing={status !== "paused"}
      volume={sound.level}
      muted={sound.muted}
      canStep={(player.queue?.length ?? 0) > 1}
      onTogglePlay={togglePlay}
      onStep={(delta) => player.step(delta) && flash()}
      onSeekBy={seekBy}
      onMute={() => changeSound({ ...sound, muted: !sound.muted })}
      onVolume={(level) => changeSound({ level, muted: false })}
      onExternal={playExternally}
    />
  );

  return (
    <div
      className={`player player--${mode} ${hidden ? "player--offscreen" : ""} ${showOverlay ? "" : "player--clean"}`}
      style={style}
      onMouseMove={() => full && flash()}
      onClick={() => {
        if (mode === "preview") player.setMode("full");
        else if (pointer && status !== "error") {
          clearTimeout(clickTimer.current);
          clickTimer.current = setTimeout(togglePlay, DOUBLE_CLICK_MS);
        }
      }}
      onDoubleClick={() => {
        if (!pointer) return;
        clearTimeout(clickTimer.current);
        void toggleFullscreen();
      }}
      onWheel={(event) => pointer && event.deltaY !== 0 && stepVolume(event.deltaY < 0 ? 0.05 : -0.05)}
    >
      <video ref={videoRef} className="player__video" playsInline />
      {(status === "loading" || status === "buffering" || status === "reconnecting") && (
        <div className="player__center">
          <div className="spinner" />
          {status === "reconnecting" && full && <p>Yeniden bağlanılıyor…</p>}
        </div>
      )}
      {status === "error" && (
        <div className="player__center player__error">
          <p className="state__title">Yayın açılamadı</p>
          {full && isTv && <p className="muted">OK: Tekrar dene · Geri: Kapat</p>}
          {pointer && (
            <>
              {canOpenExternal && <p className="muted">Sunucu dosyayı vermedi ya da görüntü biçimi desteklenmiyor. VLC çoğu biçimi açar.</p>}
              <div className="player__actions">
                <button type="button" tabIndex={-1} className="button button--primary" onClick={reload}>
                  Tekrar dene
                </button>
                {canOpenExternal && (
                  <button type="button" tabIndex={-1} className="button" onClick={playExternally}>
                    VLC ile aç
                  </button>
                )}
              </div>
            </>
          )}
        </div>
      )}
      {full && showOverlay && (live ? <LiveOverlay>{controls}</LiveOverlay> : (
        <VodOverlay time={time} seekTarget={seekTarget} status={status} onSeek={(position) => seekTo(position, 120)}>{controls}</VodOverlay>
      ))}
      {pointer && showOverlay && <ControlButton icon="back" label="Geri (Esc)" className="control--back" onClick={leave} />}
      {full && toast && <div className="toast">{toast}</div>}
      {full && source?.mode === "demo" && <div className="player__badge">DEMO</div>}
    </div>
  );
}

function LiveOverlay({ children }: { children: ReactNode }) {
  const { item, queue } = usePlayer();
  const { source, favorites } = useSession();
  const now = useNow(15_000);
  const channel = item?.channel ?? null;
  const epg = useShortEpg(source!, channel, 0);
  const { now: current, next } = nowAndNext(epg ?? [], now);
  if (!item || !channel) return null;
  return (
    <>
      <div className="overlay-top">
        <span className="overlay-top__clock">{clock(now)}</span>
      </div>
      <div className="overlay-bottom overlay-bottom--live">
        <Artwork src={channel.streamIcon} title={channel.name} className="overlay-bottom__logo" />
        <div className="overlay-bottom__body">
          <div className="overlay-bottom__title">
            {channel.num != null && <span className="channel-num">{channel.num}</span>}
            {channel.name}
            {favorites.live.includes(channel.id) && <Icon name="star" filled className="fav-star" />}
          </div>
          {current ? (
            <>
              <div className="epg-line">
                <span className="epg-line__time">
                  {clock(current.start)} – {clock(current.end)}
                </span>
                <span className="epg-line__title">{current.title}</span>
              </div>
              <ProgressBar value={epgProgress(current, now)} />
            </>
          ) : (
            <div className="epg-line muted">{epg ? "Yayın akışı bilgisi yok" : "Yayın akışı yükleniyor…"}</div>
          )}
          {next && (
            <div className="epg-line epg-line--next">
              <span className="epg-line__time">Sonra {clock(next.start)}</span>
              <span className="epg-line__title">{next.title}</span>
            </div>
          )}
        </div>
        <div className="overlay-bottom__side muted">
          {queue && `${queue.index + 1} / ${queue.length}`}
          <div className="overlay-hints">{isTv ? "▲▼ Kanal · ● Favori · Geri: Liste" : "↑ ↓ kanal · R favori"}</div>
        </div>
        {children}
      </div>
    </>
  );
}

interface VodOverlayProps {
  time: { current: number; total: number };
  seekTarget: number | null;
  status: Status;
  onSeek(position: number): void;
  children: ReactNode;
}

function VodOverlay({ time, seekTarget, status, onSeek, children }: VodOverlayProps) {
  const { item } = usePlayer();
  if (!item) return null;
  const position = seekTarget ?? time.current;
  const progress = time.total ? position / time.total : 0;
  return (
    <div className="overlay-bottom overlay-bottom--vod">
      <div className="overlay-bottom__title">{item.title}</div>
      {item.subtitle && <div className="muted">{item.subtitle}</div>}
      <div className="vod-bar">
        {isTv && <Icon name={status === "paused" ? "play" : "pause"} className="vod-bar__icon" />}
        <span>{formatDuration(position)}</span>
        {isTv ? <ProgressBar value={progress} /> : <Slider value={progress} label="Konum" onChange={(ratio) => onSeek(ratio * time.total)} />}
        <span>{formatDuration(time.total)}</span>
      </div>
      {isTv && <div className="overlay-hints">OK: Oynat/Duraklat · ◀ ▶ 10 sn · ⏪ ⏩ 30 sn · Geri: Çık</div>}
      {children}
    </div>
  );
}
