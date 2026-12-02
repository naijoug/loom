import { useContext, useEffect, useState } from "react";
import { LoaderCircle, Plus, Telescope } from "lucide-react";
import { tauriResearchApi, type ResearchSummary } from "../../api/research";
import { ReadingFrame, LibrarySearch } from "../../components/ReadingFrame";
import { hasTauriRuntime } from "../../hooks/runtime";
import { useT } from "../../i18n";
import { useAppState } from "../../state/AppStateContext";
import { NewResearchForm } from "./NewResearchForm";
import { ResearchPreviewContext } from "./previewContext";
import { ResearchView } from "./ResearchView";
import "./research.css";

export function ResearchPage() {
  const t = useT();
  const { state } = useAppState();
  const preview = useContext(ResearchPreviewContext);
  const api = preview ?? tauriResearchApi;
  const available = !!preview || hasTauriRuntime();
  const [filter, setFilter] = useState("");
  const [items, setItems] = useState<ResearchSummary[]>([]);
  const [listError, setListError] = useState("");
  const [selected, setSelected] = useState<string | null>(() => {
    try {
      return localStorage.getItem("loom-research-item");
    } catch {
      return null;
    }
  });
  const [creating, setCreating] = useState(false);
  const [revision, setRevision] = useState(0);
  useEffect(() => {
    try {
      if (selected) localStorage.setItem("loom-research-item", selected);
      else localStorage.removeItem("loom-research-item");
    } catch {
      /* per-device convenience only */
    }
  }, [selected]);
  useEffect(() => {
    if (!available) return;
    let disposed = false;
    api
      .list()
      .then((list) => {
        if (disposed) return;
        setItems(list.items);
        setListError(list.storageErrors.join("\n"));
        setSelected((current) =>
          current && list.items.some((item) => item.researchId === current)
            ? current
            : (list.items[0]?.researchId ?? null),
        );
      })
      .catch((reason) => {
        if (!disposed) setListError(String(reason));
      });
    return () => {
      disposed = true;
    };
  }, [api, available, revision]);
  useEffect(() => {
    if (!available) return;
    let unlisten: (() => void) | undefined,
      disposed = false;
    void api
      .subscribe(() => setRevision((value) => value + 1))
      .then((stop) => {
        if (disposed) stop();
        else unlisten = stop;
      });
    return () => {
      disposed = true;
      unlisten?.();
    };
  }, [api, available]);
  const showForm = creating || selected === null;
  const select = (id: string | null) => {
    setCreating(id === null);
    if (id) setSelected(id);
  };
  const matches = items.filter((item) =>
    [item.title, item.projectName].join(" ").toLocaleLowerCase().includes(filter.trim().toLocaleLowerCase()),
  );
  return (
    <ReadingFrame
      feature="research"
      side={
        <>
          <div className="chat-project-heading">
            <span>{t("researchHistory")}</span>
            <button
              type="button"
              className="chat-icon-button"
              aria-label={t("researchNew")}
              data-drawer-close
              title={t("researchNew")}
              aria-pressed={showForm}
              onClick={() => select(null)}
            >
              <Plus size={15} />
            </button>
          </div>
          <LibrarySearch value={filter} onChange={setFilter} />
          <nav className="reader-library" aria-label={t("researchHistory")}>
            <ul className="research-list">
              {matches.map((item) => (
                <li key={item.researchId}>
                  <button
                    type="button"
                    className="chat-tree-session"
                    aria-current={!showForm && item.researchId === selected ? "page" : undefined}
                    onClick={() => select(item.researchId)}
                  >
                    <span className="research-status" data-status={item.status} aria-hidden="true" />
                    <span className="chat-tree-title" title={item.title}>
                      {item.title}
                    </span>
                    {item.status === "running" ? (
                      <LoaderCircle size={12} className="chat-spin" role="img" aria-label={t("running")} />
                    ) : (
                      <small>{item.projectName ?? t("researchNoProjectLabel")}</small>
                    )}
                  </button>
                </li>
              ))}
              {items.length > 0 && !matches.length && <li className="chat-tree-empty">{t("readerNoMatches")}</li>}
              {!items.length && <li className="chat-tree-empty">{t("researchEmpty")}</li>}
            </ul>
          </nav>
          {listError && (
            <p className="research-error" role="alert">
              {listError}
            </p>
          )}
        </>
      }
    >
      {!available ? (
        <div className="research-main-empty">
          <span className="chat-empty-mark">
            <Telescope size={24} />
          </span>
          <p>{t("researchDesktopOnly")}</p>
        </div>
      ) : showForm ? (
        <NewResearchForm
          api={api}
          agents={state.agents}
          diagnostics={state.agentDiagnostics}
          providers={state.providers.providers}
          projects={state.projects.recent}
          onCreated={(id) => {
            setCreating(false);
            setSelected(id);
            setRevision((value) => value + 1);
          }}
        />
      ) : (
        <ResearchView
          key={selected}
          api={api}
          researchId={selected!}
          revision={revision}
          onDeleted={() => {
            setSelected(null);
            setRevision((value) => value + 1);
          }}
        />
      )}
    </ReadingFrame>
  );
}
