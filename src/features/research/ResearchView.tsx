import { useCallback, useEffect, useMemo, useState, type FormEvent } from "react";
import {
  BookOpen,
  ChevronRight,
  FileCode2,
  FolderTree,
  Link2,
  LoaderCircle,
  RotateCcw,
  ScrollText,
  Send,
  Square,
  Trash2,
} from "lucide-react";
import {
  lastTurn,
  type Research,
  type ResearchApi,
  type ResearchLogStream,
  type ResearchTurn,
  type ResearchTurnContent,
} from "../../api/research";
import { parseSourceTarget, type SourceReader, type SourceTarget } from "../../api/sourceFiles";
import { useT } from "../../i18n";
import type { MessageKey } from "../../i18n/en";
import { Markdown, type MarkdownLinks } from "../../components/Markdown";
import { ErrorText } from "../../components/common/ErrorText";
import { ReadingOutline, useReadingPosition } from "../../components/ReadingFrame";
import { SourceViewer } from "../../components/SourceViewer";

const RETRYABLE = ["failed", "cancelled", "interrupted"];

export function ResearchView({
  api,
  researchId,
  revision,
  onDeleted,
}: {
  api: ResearchApi;
  researchId: string;
  revision: number;
  onDeleted: () => void;
}) {
  const t = useT();
  const [research, setResearch] = useState<Research | null>(null);
  const [error, setError] = useState("");
  const [source, setSource] = useState<SourceTarget | null>(null);
  const [sourceOpen, setSourceOpen] = useState(false);
  const [logsOpen, setLogsOpen] = useState(false);
  const [confirmDelete, setConfirmDelete] = useState(false);
  const [actionError, setActionError] = useState("");
  const [position, selectPosition] = useReadingPosition(`loom-report-turn:${researchId}`);
  const [drafts, setDrafts] = useState<Record<number, string>>({});
  const [busy, setBusy] = useState(false);

  useEffect(() => {
    setSource(null);
    setSourceOpen(false);
    setLogsOpen(false);
    setConfirmDelete(false);
    setDrafts({});
    setActionError("");
  }, [researchId]);
  useEffect(() => {
    let disposed = false;
    api
      .get(researchId)
      .then((result) => {
        if (!disposed) {
          setResearch(result);
          setError("");
        }
      })
      .catch((reason) => {
        if (!disposed) setError(String(reason));
      });
    return () => {
      disposed = true;
    };
  }, [api, researchId, revision]);
  const openSource = useCallback((target: SourceTarget) => {
    setSource(target);
    setSourceOpen(true);
  }, []);
  const reader = useMemo<SourceReader>(
    () => ({
      readSource: (path, startLine, endLine) => api.readSource(researchId, path, startLine, endLine),
      listTree: (dir) => api.listTree(researchId, dir),
    }),
    [api, researchId],
  );
  if (error)
    return (
      <div className="research-main-empty">
        <p className="research-error" role="alert">
          {error}
        </p>
      </div>
    );
  if (!research || research.researchId !== researchId)
    return (
      <div className="research-main-empty" role="status">
        {t("loading")}
      </div>
    );
  const last = lastTurn(research);
  const active = research.turns.find((turn) => String(turn.index) === position) ?? last;
  const draft = active ? (drafts[active.index] ?? "") : "";
  function visit(index: number) {
    selectPosition(String(index));
    setSource(null);
    setSourceOpen(false);
    setLogsOpen(false);
    setActionError("");
  }
  const context =
    active && active.index !== last?.index
      ? `${t("researchTurn", { index: active.index })} · ${active.question.slice(0, 360)}\n\n`
      : "";
  const running = last?.status === "running";
  const retryable = !!last && RETRYABLE.includes(last.status);
  // Stale state between an action and its event is harmless: the backend rejects a second running question.
  async function act(work: () => Promise<unknown>) {
    setActionError("");
    setBusy(true);
    try {
      await work();
      return true;
    } catch (reason) {
      setActionError(String(reason));
      return false;
    } finally {
      setBusy(false);
    }
  }
  async function ask(event: FormEvent) {
    event.preventDefault();
    const question = draft.trim();
    if (!active || !question || running || busy || context.length + question.length > 8000) return;
    await act(async () => {
      const next = await api.ask(researchId, context + question);
      setResearch(next);
      setDrafts((current) => ({ ...current, [active.index]: "" }));
      const added = lastTurn(next);
      if (added) visit(added.index);
    });
  }
  async function remove() {
    try {
      await api.remove(researchId);
      onDeleted();
    } catch (reason) {
      setActionError(String(reason));
      setConfirmDelete(false);
    }
  }
  return (
    <div className="research-view" data-testid="research-view">
      <ReadingOutline>
        <nav className="reader-index" aria-label={t("readerQuestions")}>
          <h3>
            {t("readerQuestions")} <small>{research.turns.length}</small>
          </h3>
          {research.turns.map((turn) => (
            <button
              data-drawer-close
              type="button"
              key={turn.index}
              aria-current={active?.index === turn.index ? "page" : undefined}
              onClick={() => visit(turn.index)}
            >
              <span className="reader-number">{String(turn.index).padStart(2, "0")}</span>
              <span>{turn.question}</span>
            </button>
          ))}
        </nav>
      </ReadingOutline>
      <header className="research-head">
        <div className="research-title">
          <h1 title={research.title}>{research.title}</h1>
          <small>
            {research.agentName}
            {research.model ? ` · ${research.model}` : ""} · {research.projectName ?? t("researchNoProjectLabel")}
          </small>
        </div>
        <div className="research-actions">
          {running ? (
            <button type="button" onClick={() => void act(() => api.cancel(researchId))}>
              <Square size={13} aria-hidden="true" />
              {t("researchStop")}
            </button>
          ) : (
            retryable && (
              <button
                type="button"
                className="chat-primary-button"
                disabled={busy}
                onClick={() => void act(async () => setResearch(await api.retry(researchId)))}
              >
                <RotateCcw size={13} aria-hidden="true" />
                {t("researchRetry")}
              </button>
            )
          )}
          {research.projectPath && (
            <button
              type="button"
              className="chat-icon-button"
              aria-pressed={sourceOpen}
              aria-label={t("sourceBrowse")}
              title={t("sourceBrowse")}
              onClick={() => setSourceOpen(!sourceOpen)}
            >
              <FolderTree size={15} />
            </button>
          )}
          <button
            type="button"
            className="chat-icon-button"
            aria-pressed={logsOpen}
            aria-label={t("researchLogs")}
            title={t("researchLogs")}
            disabled={!last}
            onClick={() => setLogsOpen(!logsOpen)}
          >
            <ScrollText size={15} />
          </button>
          <button
            type="button"
            className="chat-icon-button"
            aria-label={t("researchDelete")}
            title={t("researchDelete")}
            disabled={running}
            onClick={() => setConfirmDelete(true)}
          >
            <Trash2 size={15} />
          </button>
        </div>
      </header>
      {confirmDelete && (
        <div className="research-banner" role="alertdialog" aria-label={t("researchDelete")}>
          <span>{t("researchDeleteConfirm", { title: research.title })}</span>
          <button type="button" onClick={() => setConfirmDelete(false)}>
            {t("cancel")}
          </button>
          <button type="button" className="research-danger" onClick={() => void remove()}>
            {t("researchDelete")}
          </button>
        </div>
      )}
      {actionError && <ErrorText text={actionError} alert className="research-error research-action-error" />}
      {logsOpen && active && (
        <JobLogs key={active.jobId} api={api} researchId={researchId} jobId={active.jobId} revision={revision} />
      )}
      <div className="research-body">
        <div className="research-paper">
          {active && (
            <TurnView
              key={active.index + ":" + active.jobId}
              api={api}
              researchId={researchId}
              turn={active}
              onSource={openSource}
            />
          )}
          <form className="research-followup" onSubmit={ask}>
            <label className="research-compose-label" htmlFor="research-followup-input">
              {t("researchFollowUp")}
              {active && <span>{t("researchTurn", { index: active.index })}</span>}
            </label>
            <textarea
              id="research-followup-input"
              rows={2}
              maxLength={8000 - context.length}
              value={draft}
              disabled={running}
              placeholder={t("researchFollowUpPlaceholder")}
              onChange={(event) => {
                const value = event.target.value;
                if (active) setDrafts((old) => ({ ...old, [active.index]: value }));
              }}
              onKeyDown={(event) => {
                if (event.key === "Enter" && !event.shiftKey && !event.nativeEvent.isComposing) void ask(event);
              }}
            />
            <button
              type="submit"
              className="chat-primary-button"
              disabled={running || busy || !draft.trim()}
              aria-label={t("researchAsk")}
              title={t("researchAsk")}
            >
              <Send size={14} aria-hidden="true" />
              {t("researchAsk")}
            </button>
          </form>
        </div>
        {sourceOpen && (
          <SourceViewer reader={reader} target={source} onOpen={openSource} onClose={() => setSourceOpen(false)} />
        )}
      </div>
    </div>
  );
}

function TurnView({
  api,
  researchId,
  turn,
  onSource,
}: {
  api: ResearchApi;
  researchId: string;
  turn: ResearchTurn;
  onSource: (target: SourceTarget) => void;
}) {
  const t = useT();
  const [content, setContent] = useState<ResearchTurnContent | null>(null);
  const [error, setError] = useState("");
  const [evidence, setEvidence] = useState(false);
  const done = turn.status === "done";
  useEffect(() => {
    if (!done) {
      setContent(null);
      setError("");
      return;
    }
    let disposed = false;
    api
      .readTurn(researchId, turn.index)
      .then((result) => {
        if (!disposed) {
          setContent(result);
          setError("");
        }
      })
      .catch((reason) => {
        if (!disposed) {
          setContent(null);
          setError(String(reason));
        }
      });
    return () => {
      disposed = true;
    };
  }, [api, researchId, turn.index, turn.jobId, done]);
  const refStatus = useMemo(() => new Map(content?.refs.map((ref) => [ref.target, ref.status]) ?? []), [content]);
  const links = useMemo<MarkdownLinks>(
    () => ({
      onSource: (target) => onSource(parseSourceTarget(target)),
      onWiki: () => undefined,
      sourceStatus: (target) => refStatus.get(target),
    }),
    [onSource, refStatus],
  );
  const invalid = content ? content.refs.filter((ref) => ref.status !== "valid").length : 0;
  return (
    <section className="research-turn" data-status={turn.status} data-testid="research-turn">
      <div className="research-question">
        <span className="research-turn-index">{t("researchTurn", { index: turn.index })}</span>
        <p>{turn.question}</p>
        {turn.context && <span className="research-chip">{t(`researchContext_${turn.context}` as MessageKey)}</span>}
        {turn.status !== "done" && turn.status !== "running" && (
          <span className="research-chip" data-status={turn.status}>
            {t(`researchStatus_${turn.status}` as MessageKey)}
          </span>
        )}
      </div>
      {content && (
        <div className="reader-tabs" role="group" aria-label={t("researchReader")}>
          <button type="button" aria-pressed={!evidence} onClick={() => setEvidence(false)}>
            <BookOpen size={15} />
            {t("readerReport")}
          </button>
          <button type="button" aria-pressed={evidence} onClick={() => setEvidence(true)}>
            <Link2 size={15} />
            {t("readerSourceRefs")}
            <small>{content.refs.length}</small>
          </button>
        </div>
      )}
      <div className="research-scroll">
        {turn.status === "running" && (
          <p className="research-running" role="status">
            <LoaderCircle size={14} className="chat-spin" aria-hidden="true" />
            {t("researchRunning")}
          </p>
        )}
        {turn.error && <ErrorText text={turn.error} className="research-error" />}
        {turn.status === "cancelled" && <p className="research-note">{t("researchCancelled")}</p>}
        {turn.warnings.length > 0 && (
          <ul className="research-warnings">
            {turn.warnings.map((warning) => (
              <li key={warning}>{warning}</li>
            ))}
          </ul>
        )}
        {invalid > 0 && <p className="research-note">{t("researchInvalidRefs", { count: invalid })}</p>}
        {error && (
          <p className="research-error" role="alert">
            {error}
          </p>
        )}
        {done && !content && !error && <p role="status">{t("loading")}</p>}
        {content && evidence && (
          <div className="research-evidence">
            <h2>{t("readerSourceRefs")}</h2>
            {!content.refs.length && <p>{t("researchNoRefs")}</p>}
            {content.refs.map((ref) => (
              <button
                type="button"
                key={ref.target}
                disabled={ref.status !== "valid"}
                onClick={() =>
                  onSource({ path: ref.path, startLine: ref.startLine || undefined, endLine: ref.endLine || undefined })
                }
              >
                <FileCode2 size={18} />
                <span>
                  <strong>{ref.path}</strong>
                  <small>
                    {ref.status === "valid"
                      ? ref.startLine
                        ? `L${ref.startLine}–${ref.endLine}`
                        : t("sourceViewer")
                      : t("researchRefMissing")}
                  </small>
                </span>
                <ChevronRight size={15} />
              </button>
            ))}
          </div>
        )}
        {content && (
          <article hidden={evidence} className="research-report">
            <Markdown text={content.markdown} links={links} />
          </article>
        )}
      </div>
    </section>
  );
}

function JobLogs({
  api,
  researchId,
  jobId,
  revision,
}: {
  api: ResearchApi;
  researchId: string;
  jobId: string;
  revision: number;
}) {
  const t = useT();
  const [stream, setStream] = useState<ResearchLogStream>("stdout");
  const [text, setText] = useState("");
  const [more, setMore] = useState(false);
  const [error, setError] = useState("");
  useEffect(() => {
    let disposed = false;
    api
      .readLogs(researchId, jobId, stream, 0)
      .then((chunk) => {
        if (!disposed) {
          setText(chunk.text);
          setMore(chunk.hasMore);
          setError("");
        }
      })
      .catch((reason) => {
        if (!disposed) setError(String(reason));
      });
    return () => {
      disposed = true;
    };
  }, [api, researchId, jobId, stream, revision]);
  return (
    <section className="research-logs" aria-label={t("researchLogs")}>
      <div role="tablist">
        {(["stdout", "stderr", "prompt"] as const).map((name) => (
          <button key={name} type="button" role="tab" aria-selected={stream === name} onClick={() => setStream(name)}>
            {name}
          </button>
        ))}
        <code>{jobId}</code>
      </div>
      {error ? <p className="research-error">{error}</p> : <pre>{text || t("researchLogsEmpty")}</pre>}
      {more && <p className="research-note">{t("researchLogsTruncated")}</p>}
    </section>
  );
}
