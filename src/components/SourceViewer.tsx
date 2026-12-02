import { useEffect, useRef, useState } from "react";
import { ChevronRight, ExternalLink, File, Folder, FolderTree, X } from "lucide-react";
import type { SourceReader, SourceTarget, SourceText, TreeEntry } from "../api/sourceFiles";
import { useT } from "../i18n";
import "./SourceViewer.css";

/** Read-only view of a feature's source root (Learn checkout, Research project) with the cited range highlighted. `reader` must be stable per root. */
export function SourceViewer({
  reader,
  target,
  onOpen,
  onClose,
  closeLabel,
  onAsk,
  onPermalink,
}: {
  reader: SourceReader;
  target: SourceTarget | null;
  onOpen: (target: SourceTarget) => void;
  onClose: () => void;
  closeLabel?: string;
  onAsk?: (target: Required<SourceTarget>) => void;
  onPermalink?: (target: Required<SourceTarget>) => void;
}) {
  const t = useT();
  const [source, setSource] = useState<SourceText | null>(null);
  const [error, setError] = useState("");
  const [browsing, setBrowsing] = useState(!target);
  const [dir, setDir] = useState("");
  const [entries, setEntries] = useState<TreeEntry[]>([]);
  const codePane = useRef<HTMLDivElement>(null);
  const [selection, setSelection] = useState<Required<SourceTarget> | null>(null);
  useEffect(() => {
    setSelection(null);
    if (!onAsk || !source || browsing) return;
    const update = () => {
      const sel = window.getSelection();
      if (!sel || sel.isCollapsed || !sel.rangeCount) return;
      const range = sel.getRangeAt(0);
      const line = (node: Node) => {
        const element = node.nodeType === 1 ? (node as Element) : node.parentElement;
        return codePane.current?.contains(element)
          ? Number(element?.closest<HTMLElement>("[data-line]")?.dataset.line)
          : 0;
      };
      const first = line(range.startContainer),
        last = line(range.endContainer);
      if (first && last) setSelection({ path: source.path, startLine: first, endLine: last });
    };
    document.addEventListener("selectionchange", update);
    return () => document.removeEventListener("selectionchange", update);
  }, [onAsk, source, browsing, target]);
  const highlight = useRef<HTMLDivElement>(null);
  useEffect(() => {
    if (target) setBrowsing(false);
  }, [target]);
  useEffect(() => {
    if (!target) {
      setSource(null);
      return;
    }
    let disposed = false;
    setError("");
    setSource(null);
    reader
      .readSource(target.path, target.startLine, target.endLine)
      .then((result) => {
        if (!disposed) setSource(result);
      })
      .catch((reason) => {
        if (!disposed) {
          setSource(null);
          setError(String(reason));
        }
      });
    return () => {
      disposed = true;
    };
  }, [reader, target]);
  // Scroll only the code pane: scrollIntoView would also shift the host's overflow-hidden columns and hide its header.
  useEffect(() => {
    const line = highlight.current,
      pane = line?.closest<HTMLElement>(".source-code");
    if (line && pane)
      pane.scrollTop +=
        line.getBoundingClientRect().top -
        pane.getBoundingClientRect().top -
        (pane.clientHeight - line.offsetHeight) / 2;
  }, [source]);
  useEffect(() => {
    if (!browsing) return;
    let disposed = false;
    reader
      .listTree(dir)
      .then((result) => {
        if (!disposed) setEntries(result);
      })
      .catch((reason) => {
        if (!disposed) setError(String(reason));
      });
    return () => {
      disposed = true;
    };
  }, [reader, dir, browsing]);
  const lines = source ? source.text.replace(/\n$/, "").split("\n") : [];
  const start = target?.startLine ?? 0,
    end = target?.endLine ?? start;
  const selected =
    selection ??
    (target && source?.totalLines
      ? { path: target.path, startLine: start || source.firstLine, endLine: end || source.firstLine }
      : null);
  const crumbs = dir ? dir.split("/") : [];
  return (
    <aside className="source-viewer" aria-label={t("sourceViewer")}>
      <header>
        <button
          type="button"
          className="chat-icon-button"
          aria-pressed={browsing}
          aria-label={t("sourceBrowse")}
          title={t("sourceBrowse")}
          onClick={() => setBrowsing(!browsing)}
        >
          <FolderTree size={15} />
        </button>
        <code title={target?.path}>
          {browsing
            ? `/${dir}`
            : target
              ? `${target.path}${start ? `:${start}${end > start ? `-${end}` : ""}` : ""}`
              : t("sourceViewer")}
        </code>
        <button
          type="button"
          className={closeLabel ? "source-return" : "chat-icon-button"}
          aria-label={closeLabel ?? t("close")}
          title={closeLabel ?? t("close")}
          onClick={onClose}
        >
          {closeLabel ?? <X size={15} />}
        </button>
      </header>
      {onAsk && !browsing && selected && (
        <div className="source-ask">
          <span>
            {t("learnSelection")} · L{selected.startLine}–{selected.endLine}
          </span>
          <button
            type="button"
            className="learn-secondary-button"
            disabled={selected.endLine - selected.startLine >= 80}
            onClick={() => onAsk(selected)}
          >
            {t("learnAskSelection")}
          </button>
          {onPermalink && (
            <button
              type="button"
              className="chat-icon-button"
              title={t("learnOpenGithub")}
              aria-label={t("learnOpenGithub")}
              onClick={() => onPermalink(selected)}
            >
              <ExternalLink size={14} />
            </button>
          )}
        </div>
      )}
      {error && (
        <p className="source-error" role="alert">
          {error}
        </p>
      )}
      {browsing ? (
        <div className="source-tree">
          <nav className="source-crumbs">
            <button type="button" onClick={() => setDir("")}>
              {t("sourceRoot")}
            </button>
            {crumbs.map((part, index) => (
              <span key={index}>
                <ChevronRight size={12} aria-hidden="true" />
                <button type="button" onClick={() => setDir(crumbs.slice(0, index + 1).join("/"))}>
                  {part}
                </button>
              </span>
            ))}
          </nav>
          <ul>
            {entries.map((entry) => (
              <li key={entry.path}>
                <button
                  type="button"
                  disabled={entry.kind === "symlink"}
                  onClick={() => (entry.kind === "dir" ? setDir(entry.path) : onOpen({ path: entry.path }))}
                >
                  {entry.kind === "dir" ? (
                    <Folder size={14} aria-hidden="true" />
                  ) : (
                    <File size={14} aria-hidden="true" />
                  )}
                  <span>{entry.name}</span>
                </button>
              </li>
            ))}
          </ul>
        </div>
      ) : source ? (
        <div ref={codePane} className="source-code" role="region" aria-label={source.path}>
          {source.truncated && (
            <p className="source-note">
              {t("sourceTruncated", {
                first: source.firstLine,
                last: source.firstLine + lines.length - 1,
                total: source.totalLines,
              })}
            </p>
          )}
          {start > source.totalLines && (
            <p className="source-error">{t("sourceRangeMissing", { total: source.totalLines })}</p>
          )}
          <pre>
            {lines.map((line, index) => {
              const number = source.firstLine + index;
              const marked = start > 0 && number >= start && number <= end;
              return (
                <div
                  key={number}
                  data-line={number}
                  className="source-code-line"
                  data-marked={marked || undefined}
                  ref={marked && number === start ? highlight : undefined}
                >
                  <span className="source-code-number" aria-hidden="true">
                    {number}
                  </span>
                  <code>{line || " "}</code>
                </div>
              );
            })}
          </pre>
        </div>
      ) : (
        !error && <p className="source-note">{t("sourcePick")}</p>
      )}
    </aside>
  );
}
