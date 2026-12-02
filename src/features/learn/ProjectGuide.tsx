import { ArrowRight, FileCode2, Layers3, Route } from "lucide-react";
import type { LearnArchitecture } from "../../api/learn";
import type { SourceTarget } from "../../api/sourceFiles";
import { useT } from "../../i18n";

export function ProjectGuide({
  architecture,
  onArchitecture,
  onRoute,
  onSource,
}: {
  architecture: LearnArchitecture;
  onArchitecture: () => void;
  onRoute: (index: number) => void;
  onSource: (target: SourceTarget) => void;
}) {
  const t = useT();
  const { project, layers, modules, routes = [] } = architecture;
  return (
    <div className="learn-guide">
      <div className="guide-intro">
        <header>
          <h1>{project.name}</h1>
          <p>{project.summary || project.overview}</p>
          <ul className="guide-stack">
            {project.techStack.map((tech, i) => (
              <li key={i}>{tech}</li>
            ))}
          </ul>
        </header>
        <button type="button" className="guide-map" onClick={onArchitecture}>
          <span className="guide-map-title">
            <Layers3 size={17} />
            {t("learnStageArchitecture")}
            <ArrowRight size={17} />
          </span>
          {layers.slice(0, 4).map((layer) => (
            <span className="guide-layer" key={layer.id}>
              <span>{layer.title}</span>
              <span className="guide-layer-modules">
                {layer.moduleIds.slice(0, 2).map((id) => (
                  <span key={id}>{modules.find((m) => m.id === id)?.title ?? id}</span>
                ))}
                {layer.moduleIds.length > 2 && <small>+{layer.moduleIds.length - 2}</small>}
              </span>
            </span>
          ))}
          <small>{t("guideMapSize", { layers: layers.length, modules: modules.length })}</small>
        </button>
      </div>
      {routes.length > 0 && (
        <section className="guide-routes">
          <h2>{t("learnWalk")}</h2>
          {routes.map((route, i) => (
            <button type="button" key={i} className="learn-route-entry" onClick={() => onRoute(i)}>
              <Route size={18} />
              <span>
                <strong>{route.title}</strong>
                <small>
                  {t("guideSteps", { count: route.steps.length })} ·{" "}
                  {Array.from(
                    new Set(route.steps.map((s) => modules.find((m) => m.id === s.moduleId)?.title).filter(Boolean)),
                  ).join(" → ")}
                </small>
              </span>
              <ArrowRight size={17} />
            </button>
          ))}
        </section>
      )}
      {project.entryPoints.length > 0 && (
        <section className="guide-sources">
          <h2>{t("guideEntryPoints")}</h2>
          {project.entryPoints.map((entry, i) => (
            <button
              type="button"
              key={i}
              className="guide-source"
              onClick={() => onSource({ path: entry.path, startLine: entry.line, endLine: entry.line })}
            >
              <FileCode2 size={16} />
              <span>
                <code>
                  {entry.path} · L{entry.line}
                </code>
                <small>{entry.why}</small>
              </span>
              <ArrowRight size={15} />
            </button>
          ))}
        </section>
      )}
    </div>
  );
}
