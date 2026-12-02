import { useEffect, useRef, useState } from "react";
import { X } from "lucide-react";
import { type LearnApi, type LearnStudyDetail, type TutorQuestion } from "../../api/learn";
import { Markdown, type MarkdownLinks } from "../../components/Markdown";
import { ErrorText } from "../../components/common/ErrorText";
import { useT } from "../../i18n";

export function StudyTutor({
  api,
  detail,
  hidden,
  pageId,
  source,
  links,
  onClose,
  busy,
}: {
  api: LearnApi;
  detail: LearnStudyDetail;
  hidden?: boolean;
  pageId: string;
  source?: TutorQuestion["source"];
  links: MarkdownLinks;
  onClose: () => void;
  busy: boolean;
}) {
  const t = useT();
  const [draft, setDraft] = useState("");
  const [sending, setSending] = useState(false);
  const [error, setError] = useState("");
  const study = detail.study;
  const version = detail.website?.version ?? study.commit;
  const pageTitle = (id: string) => study.pages.find((p) => p.pageId === id)?.title ?? id;
  const history = detail.turns ?? [];
  const historyPane = useRef<HTMLDivElement>(null);
  const last = history[history.length - 1];
  useEffect(() => {
    const pane = historyPane.current;
    if (pane) pane.scrollTop = pane.scrollHeight;
  }, [last?.jobId, last?.answer]);
  async function send(question: string, original?: TutorQuestion) {
    if (!version || sending || busy || !question.trim()) return;
    setSending(true);
    setError("");
    try {
      await api.ask(study.studyId, original ?? { pageId, version, source, question: question.trim() });
      setDraft("");
    } catch (e) {
      setError(String(e));
    } finally {
      setSending(false);
    }
  }
  return (
    <aside hidden={hidden} className="source-viewer learn-tutor" aria-label={t("learnTutor")}>
      <header>
        <strong>{t("learnTutor")}</strong>
        <button type="button" className="chat-icon-button" onClick={onClose} aria-label={t("close")}>
          <X size={15} />
        </button>
      </header>
      <div ref={historyPane} className="learn-tutor-history" aria-live="polite">
        {history.map((turn) => (
          <section key={turn.jobId}>
            <small>
              {pageTitle(turn.input.pageId)}{" "}
              {turn.input.source && (
                <button
                  type="button"
                  onClick={() =>
                    links.onSource(
                      `${turn.input.source!.path}#L${turn.input.source!.startLine}-L${turn.input.source!.endLine}`,
                    )
                  }
                >
                  {turn.input.source.path} · L{turn.input.source.startLine}–{turn.input.source.endLine}
                </button>
              )}
            </small>
            <h4>{turn.input.question}</h4>
            {turn.answer ? (
              <Markdown
                text={turn.answer}
                links={{ ...links, sourceStatus: (target) => turn.refs.find((r) => r.target === target)?.status }}
              />
            ) : (
              <p>
                {t(
                  study.stages.some((s) => s.jobId === turn.jobId && s.status === "running")
                    ? "learnThinking"
                    : "learnUnanswered",
                )}
                {!busy && turn.input.version === version && (
                  <button type="button" disabled={sending} onClick={() => void send(turn.input.question, turn.input)}>
                    {t("learnRetry")}
                  </button>
                )}
              </p>
            )}
          </section>
        ))}
      </div>
      <form
        onSubmit={(e) => {
          e.preventDefault();
          void send(draft);
        }}
      >
        <label htmlFor="learn-question">
          {source ? `${source.path} · L${source.startLine}–${source.endLine}` : pageTitle(pageId)}
        </label>
        <textarea
          id="learn-question"
          autoFocus
          maxLength={2000}
          value={draft}
          onChange={(e) => setDraft(e.target.value)}
          placeholder={t("learnAskPlaceholder")}
        />
        <div>
          <button type="button" className="learn-secondary-button" onClick={() => setDraft(t("learnHintQuestion"))}>
            {t("learnHint")}
          </button>
          <button type="submit" className="chat-primary-button" disabled={!version || busy || sending || !draft.trim()}>
            {t("learnAsk")}
          </button>
        </div>
        {busy && <small>{t("learnWaitJob")}</small>}
        {error && <ErrorText text={error} alert />}
      </form>
    </aside>
  );
}
