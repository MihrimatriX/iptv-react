import type { MouseEvent, PointerEvent, ReactNode } from "react";
import { Icon, type IconName } from "../components/icons";
import { ProgressBar } from "../components/Feedback";
import { canOpenExternal } from "../platform";
import { toggleFullscreen, useFullscreen } from "./fullscreen";

// Mouse controls for the desktop app and browsers. TVs use the remote and
// never render these.

/** Keeps a click on a control from also toggling playback on the video below. */
const contain = (event: MouseEvent) => event.stopPropagation();

export function ControlButton({ icon, label, onClick, className }: { icon: IconName; label: string; onClick(): void; className?: string }) {
  return (
    <button
      type="button"
      tabIndex={-1}
      className={`control ${className ?? ""}`}
      title={label}
      aria-label={label}
      onDoubleClick={contain}
      onClick={(event) => {
        event.stopPropagation();
        onClick();
      }}
    >
      <Icon name={icon} />
    </button>
  );
}

/** Horizontal slider, 0..1. Used for the position and the volume. */
export function Slider({ value, label, className, onChange }: { value: number; label: string; className?: string; onChange(value: number): void }) {
  const update = (event: PointerEvent<HTMLDivElement>) => {
    const box = event.currentTarget.getBoundingClientRect();
    if (box.width) onChange(Math.min(1, Math.max(0, (event.clientX - box.left) / box.width)));
  };
  return (
    <div
      className={`slider ${className ?? ""}`}
      role="slider"
      aria-label={label}
      aria-valuemin={0}
      aria-valuemax={100}
      aria-valuenow={Math.round(value * 100)}
      onClick={contain}
      onDoubleClick={contain}
      onPointerDown={(event) => {
        event.currentTarget.setPointerCapture(event.pointerId);
        update(event);
      }}
      onPointerMove={(event) => event.buttons === 1 && update(event)}
    >
      <ProgressBar value={value} />
    </div>
  );
}

interface ControlsProps {
  live: boolean;
  playing: boolean;
  volume: number;
  muted: boolean;
  canStep: boolean;
  children?: ReactNode;
  onTogglePlay(): void;
  onStep(delta: number): void;
  onSeekBy(seconds: number): void;
  onMute(): void;
  onVolume(value: number): void;
  onExternal(): void;
}

export function Controls(props: ControlsProps) {
  const { live, playing, volume, muted, canStep } = props;
  const fullscreen = useFullscreen();
  const unit = live ? "kanal" : "bölüm";
  return (
    <div className="controls">
      {canStep && <ControlButton icon="previous" label={`Önceki ${unit}`} onClick={() => props.onStep(-1)} />}
      {!live && <ControlButton icon="rewind" label="10 saniye geri (←)" onClick={() => props.onSeekBy(-10)} />}
      <ControlButton
        icon={playing ? "pause" : "play"}
        label={playing ? "Duraklat (Boşluk)" : "Oynat (Boşluk)"}
        className="control--main"
        onClick={props.onTogglePlay}
      />
      {!live && <ControlButton icon="forward" label="10 saniye ileri (→)" onClick={() => props.onSeekBy(10)} />}
      {canStep && <ControlButton icon="next" label={`Sonraki ${unit}`} onClick={() => props.onStep(1)} />}
      <ControlButton icon={muted || volume === 0 ? "muted" : "volume"} label={muted ? "Sesi aç (M)" : "Sesi kapat (M)"} onClick={props.onMute} />
      <Slider className="slider--volume" label="Ses" value={muted ? 0 : volume} onChange={props.onVolume} />
      <span className="controls__spacer" />
      {canOpenExternal && <ControlButton icon="external" label="VLC / mpv ile aç" onClick={props.onExternal} />}
      <ControlButton
        icon={fullscreen ? "shrink" : "expand"}
        label={fullscreen ? "Tam ekrandan çık (F)" : "Tam ekran (F)"}
        onClick={() => void toggleFullscreen()}
      />
    </div>
  );
}
