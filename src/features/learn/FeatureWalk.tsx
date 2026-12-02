import { useState } from "react";
import type { LearnArchitecture } from "../../api/learn";
import type { SourceTarget } from "../../api/sourceFiles";
import { useT } from "../../i18n";

export function FeatureWalk({
  studyId,
  initialRoute,
  architecture,
  onSource,
  onAsk,
  onDiagram,
  onModule,
}: {
  studyId: string;
  initialRoute?: number;
  architecture: LearnArchitecture;
  onSource: (s: SourceTarget) => void;
  onAsk: (s: Required<SourceTarget>) => void;
  onDiagram: (module: string) => void;
  onModule: (id: string) => void;
}) {
  const t = useT();
  const key = `loom-learn-route:${studyId}`;
  const [[routeIndex, stepIndex], setPosition] = useState<[number, number]>(() => {
    try {
      const pos = JSON.parse(localStorage.getItem(key) ?? "null");
      if (
        Array.isArray(pos) &&
        pos.length === 2 &&
        pos.every(Number.isInteger) &&
        (initialRoute === undefined || pos[0] === initialRoute)
      )
        return [pos[0], pos[1]];
    } catch {
      /* no persisted position */
    }
    return [initialRoute ?? 0, 0];
  });
  const routes = architecture.routes ?? [];
  const route = routes[routeIndex] ?? routes[0];
  if (!route?.steps.length) return null;
  const index = route.steps[stepIndex] ? stepIndex : 0;
  const step = route.steps[index];
  const module = architecture.modules.find((m) => m.id === step.moduleId);
  function move(r: number, s: number) {
    setPosition([r, s]);
    try {
      localStorage.setItem(key, JSON.stringify([r, s]));
    } catch {
      /* per-device position */
    }
  }
  return (
    <section className="learn-walk">
      <h1>{route.title}</h1>
      {routes.length > 1 && (
        <select
          aria-label={t("learnWalk")}
          value={routes.indexOf(route)}
          onChange={(e) => move(Number(e.target.value), 0)}
        >
          {routes.map((r, i) => (
            <option key={i} value={i}>
              {r.title}
            </option>
          ))}
        </select>
      )}
      <ol className="walk-timeline" aria-label={t("guideRouteSteps")}>
        {route.steps.map((s, i) => (
          <li key={i}>
            <button
              type="button"
              aria-current={i === index ? "step" : undefined}
              onClick={() => move(routes.indexOf(route), i)}
            >
              <span>{i + 1}</span>
              <strong>{architecture.modules.find((m) => m.id === s.moduleId)?.title ?? s.moduleId}</strong>
            </button>
          </li>
        ))}
      </ol>
      <div className="learn-walk-step">
        <small>
          {index + 1} / {route.steps.length} · {module?.title}
        </small>
        <h4>{step.source.why}</h4>
        <dl>
          <dt>{t("learnInput")}</dt>
          <dd>{step.input}</dd>
          <dt>{t("learnOutput")}</dt>
          <dd>{step.output}</dd>
        </dl>
        <button type="button" className="loom-src-link" data-status="valid" onClick={() => onSource(step.source)}>
          {step.source.path} · L{step.source.startLine}–{step.source.endLine}
        </button>
      </div>
      <nav aria-label={t("learnWalk")}>
        <button type="button" onClick={() => onModule(`module:${step.moduleId}`)}>
          {module?.title}
        </button>
        <button type="button" onClick={() => onAsk(step.source)}>
          {t("learnAskStep")}
        </button>
        <button type="button" onClick={() => onDiagram(step.moduleId)}>
          {t("learnLocate")}
        </button>
        <button type="button" disabled={!index} onClick={() => move(routes.indexOf(route), index - 1)}>
          {t("learnPrev")}
        </button>
        <button
          type="button"
          disabled={index + 1 >= route.steps.length}
          onClick={() => move(routes.indexOf(route), index + 1)}
        >
          {t("learnNext")}
        </button>
      </nav>
    </section>
  );
}
