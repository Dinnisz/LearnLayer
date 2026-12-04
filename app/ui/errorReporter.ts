// Sends this window's uncaught errors to the LearnLayer API (core/ai/errorReport.ts says what a report holds). Only in
// a release build of the app: development and the browser keep their errors in the console.

import { endpoint } from "@core/ai/aiGateway";
import { clientErrorsPath, describeError, ReportBudget, type ErrorReport } from "@core/ai/errorReport";
import { appConfig, isTauri, nativeFetch } from "./native";

let installed = false;

/** Which window this is, from its page: main, overlay, pill or reader. */
function windowName(): string {
  const page = location.pathname.split("/").pop() ?? "";
  return page.replace(/\.html$/, "") || "main";
}

export async function installErrorReporter(): Promise<void> {
  if (installed || !isTauri) return;
  installed = true;
  const config = await appConfig();
  if (config.debug) return;
  const budget = new ReportBudget();
  const url = endpoint(clientErrorsPath, config.apiBase);

  const send = (kind: ErrorReport["kind"], thrown: unknown) => {
    const described = describeError(thrown);
    if (!described || !budget.take(described.message)) return;
    const report: ErrorReport = {
      kind,
      ...described,
      window: windowName(),
      version: config.version,
      platform: config.platform,
    };
    // A report that can't be sent is dropped: it must never become an error of its own.
    void nativeFetch(url, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body: JSON.stringify(report),
    }).catch(() => undefined);
  };

  window.addEventListener("error", (event) => send("error", event.error ?? event.message));
  window.addEventListener("unhandledrejection", (event) => send("rejection", event.reason));
}
