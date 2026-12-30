import { useId, useLayoutEffect, useRef, useState } from "react";
import {
  maxReportDetails,
  reportKinds,
  supportAddress,
  type ReportKind,
  type ReportSubject,
} from "@core/support/report";
import { accountModel } from "../account/accountStore";
import { useT } from "../i18n";
import { appConfig } from "../native";
import "./report.css";

type Status = "closed" | "open" | "sending" | "sent" | "failed";

/**
 * Reports a wrong or unsuitable explanation: a small menu to say what is wrong, sent with the exercise and its
 * solution to the admin panel. The Microsoft Store asks this of apps with live AI content (policy 11.16). Nothing is
 * sent before «Send».
 */
export function ReportButton({ subject, className }: { subject: () => ReportSubject; className?: string }) {
  const t = useT();
  const name = useId();
  const [status, setStatus] = useState<Status>("closed");
  const [kind, setKind] = useState<ReportKind | null>(null);
  const [details, setDetails] = useState("");

  const send = async () => {
    if (!kind) return;
    setStatus("sending");
    try {
      const { version, platform } = await appConfig();
      const sent = await (await accountModel()).report({ ...subject(), kind, details, version, platform });
      if (!sent) throw new Error("signed out");
      setKind(null);
      setDetails("");
      setStatus("sent");
    } catch {
      setStatus("failed");
    }
  };

  const isOpen = status === "open" || status === "sending" || status === "failed";
  // Up when it fits there, over the solution; else down (a short explanation leaves the button near the top).
  const menu = useRef<HTMLFormElement>(null);
  const [opensDown, setOpensDown] = useState(false);
  useLayoutEffect(() => {
    const button = menu.current?.parentElement?.getBoundingClientRect();
    if (!isOpen || !menu.current || !button) return;
    const above = button.top;
    setOpensDown(menu.current.offsetHeight + 18 > above && window.innerHeight - button.bottom > above);
  }, [isOpen]);

  return (
    <span className="report">
      <button
        type="button"
        className={className}
        aria-expanded={isOpen}
        onClick={() => setStatus(isOpen ? "closed" : "open")}
      >
        {t("Report a problem")}
      </button>
      {status === "sent" && (
        <span className="report-note" role="status">
          {t("Thank you. We’ll look at it.")}
        </span>
      )}
      {isOpen && (
        <form
          ref={menu}
          className={opensDown ? "report-menu below" : "report-menu"}
          aria-label={t("Report a problem")}
          onSubmit={(event) => {
            event.preventDefault();
            void send();
          }}
        >
          <fieldset disabled={status === "sending"}>
            <legend>{t("What is wrong?")}</legend>
            {reportKinds.map(([value, label], index) => (
              <label key={value}>
                <input
                  type="radio"
                  name={name}
                  checked={kind === value}
                  autoFocus={index === 0}
                  onChange={() => setKind(value)}
                />
                {t(label)}
              </label>
            ))}
            <textarea
              rows={3}
              maxLength={maxReportDetails}
              value={details}
              onChange={(event) => setDetails(event.target.value)}
              placeholder={t("Tell us more (optional)")}
              aria-label={t("Tell us more (optional)")}
            />
            <p className="report-privacy">{t("We receive the exercise, its solution and your account’s email.")}</p>
            {status === "failed" && (
              <p className="report-failed" role="alert">
                {t("Couldn’t send it. Try again, or write to %@.", supportAddress)}
              </p>
            )}
            <div className="report-buttons">
              <button type="button" onClick={() => setStatus("closed")}>
                {t("Cancel")}
              </button>
              <button type="submit" className="report-send" disabled={kind === null}>
                {status === "sending" ? t("Sending…") : t("Send")}
              </button>
            </div>
          </fieldset>
        </form>
      )}
    </span>
  );
}
