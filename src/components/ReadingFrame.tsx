import { createContext, useContext, useEffect, useRef, useState, type ReactNode } from "react";
import { createPortal } from "react-dom";
import { BookOpen, MessagesSquare, PanelLeftOpen, Search, Telescope, X } from "lucide-react";
import { useT } from "../i18n";
import "./ReadingFrame.css";

type Feature = "learn" | "research" | "discuss";
const icons = { learn: BookOpen, research: Telescope, discuss: MessagesSquare };
const OutlineHost = createContext<HTMLDivElement | null>(null);

export function ReadingOutline({ children }: { children: ReactNode }) {
  const host = useContext(OutlineHost);
  return host ? createPortal(children, host) : null;
}

export function ReadingFrame({ feature, side, children }: { feature: Feature; side: ReactNode; children: ReactNode }) {
  const t = useT();
  const [drawer, setDrawer] = useState(false);
  const toggle = useRef<HTMLButtonElement>(null);
  const aside = useRef<HTMLElement>(null);
  const [outline, setOutline] = useState<HTMLDivElement | null>(null);
  const Icon = icons[feature];
  const close = () => {
    setDrawer(false);
    toggle.current?.focus();
  };
  useEffect(() => {
    if (!drawer) return;
    const media = window.matchMedia("(max-width:759px)");
    const resize = () => {
      if (!media.matches) setDrawer(false);
    };
    const key = (e: KeyboardEvent) => {
      if (e.key === "Escape" && !e.defaultPrevented) {
        e.preventDefault();
        close();
      }
      if (e.key === "Tab" && aside.current) {
        const controls = Array.from(
          aside.current.querySelectorAll<HTMLElement>('button:not([disabled]),input:not([disabled]),[tabindex="0"]'),
        ).filter((el) => el.offsetWidth > 0);
        const first = controls[0],
          last = controls[controls.length - 1];
        if (e.shiftKey && document.activeElement === first) {
          e.preventDefault();
          last?.focus();
        } else if (!e.shiftKey && document.activeElement === last) {
          e.preventDefault();
          first?.focus();
        }
      }
    };
    aside.current?.querySelector<HTMLElement>("button:not([disabled])")?.focus();
    document.addEventListener("keydown", key);
    media.addEventListener("change", resize);
    return () => {
      document.removeEventListener("keydown", key);
      media.removeEventListener("change", resize);
    };
  }, [drawer]);
  const label = feature === "learn" ? t("learnContents") : t("readerNavigation");
  return (
    <div
      className={`chat-page reading-frame ${feature}-page`}
      data-feature={feature}
      data-testid={`${feature}-page`}
      data-drawer={drawer || undefined}
      onClick={(e) => {
        if (drawer && (e.target as Element).closest("[data-drawer-close],.chat-tree-session:not([role=menuitemradio])"))
          close();
      }}
    >
      <aside
        ref={aside}
        className={`chat-project-tree reading-sidebar ${feature}-sidebar`}
        id={`${feature}-navigation`}
        aria-label={label}
      >
        <header className="reader-brand" data-tauri-drag-region>
          <Icon size={17} />
          <strong>{t(feature)}</strong>
          <button className="chat-icon-button reader-close" aria-label={t("close")} onClick={close}>
            <X size={15} />
          </button>
        </header>
        {side}
        <div className="reader-outline-host" ref={setOutline} />
      </aside>
      {drawer && <div className="reader-scrim" onClick={close} />}
      <main className={`chat-main ${feature}-main`}>
        <div className="chat-window-bar reader-window" data-tauri-drag-region>
          <button
            ref={toggle}
            type="button"
            className={`chat-icon-button reader-toggle ${feature}-drawer-toggle`}
            aria-label={label}
            title={label}
            aria-controls={`${feature}-navigation`}
            aria-expanded={drawer}
            onClick={() => setDrawer(!drawer)}
          >
            <PanelLeftOpen size={16} />
          </button>
        </div>
        <OutlineHost.Provider value={outline}>{children}</OutlineHost.Provider>
      </main>
    </div>
  );
}

export function LibrarySearch({ value, onChange }: { value: string; onChange: (s: string) => void }) {
  const t = useT();
  return (
    <label className="reader-search">
      <Search size={14} />
      <input
        type="search"
        value={value}
        onChange={(e) => onChange(e.target.value)}
        aria-label={t("readerSearch")}
        placeholder={t("readerSearch")}
      />
    </label>
  );
}

/** Last explicitly visited item. Callers key the view by record ID. */
export function useReadingPosition(key: string) {
  const [value, setValue] = useState(() => {
    try {
      return localStorage.getItem(key) ?? "";
    } catch {
      return "";
    }
  });
  function select(next: string) {
    setValue(next);
    try {
      localStorage.setItem(key, next);
    } catch {
      /* device storage is optional */
    }
  }
  return [value, select] as const;
}
