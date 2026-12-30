import { useState } from "react";
import { reportAddress, reportLink } from "@core/support/report";
import { useT } from "../i18n";
import { appConfig, openMail } from "../native";

/**
 * Reports a wrong or unsuitable explanation: opens an email to support, already filled in, in the student's mail app.
 * The Microsoft Store asks this of apps with live AI content (policy 11.16). `answer` is only what is on screen.
 */
export function ReportButton({
  question,
  answer,
  className,
}: {
  question: string;
  answer: string;
  className?: string;
}) {
  const t = useT();
  const [opened, setOpened] = useState(false);
  const report = async () => {
    // The address shows even when the computer has no mail app to open.
    setOpened(true);
    const { version, platform } = await appConfig();
    await openMail(
      reportLink({
        subject: t("Problem with a LearnLayer explanation"),
        prompt: t("What is wrong with this explanation?"),
        excerpts: [
          { title: t("Question"), text: question },
          { title: t("Answer"), text: answer },
        ],
        footer: `LearnLayer ${version} · ${platform}`,
      }),
    );
  };
  return (
    <>
      <button type="button" className={className} onClick={() => void report().catch(() => undefined)}>
        {t("Report a problem")}
      </button>
      {opened && (
        <span className="report-note" role="status">
          {t("Tell us what is wrong in the email that opens, or write to %@.", reportAddress)}
        </span>
      )}
    </>
  );
}
