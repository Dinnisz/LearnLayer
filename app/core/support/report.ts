/** Where reports of a wrong or unsuitable explanation go: the support inbox, sent by the student's own mail app. */
export const reportAddress = "ola@getlearnlayer.com";

/** Mail apps on Windows cut or refuse a longer link. */
export const reportLinkLimit = 1900;

export interface ReportMail {
  subject: string;
  /** Where the student writes what is wrong, already in the app's language. */
  prompt: string;
  /** Titled excerpts, such as the question and the answer shown. Empty ones are left out. */
  excerpts: { title: string; text: string }[];
  /** The app's version and system, to find the problem. */
  footer: string;
}

function clipped(text: string, limit: number): string {
  // By code point: half a surrogate pair can't be put in a link.
  const characters = [...text.trim()];
  return characters.length <= limit ? characters.join("") : `${characters.slice(0, limit).join("").trimEnd()}…`;
}

function link(mail: ReportMail, limit: number): string {
  const excerpts = mail.excerpts
    .filter(({ text }) => text.trim() !== "")
    .map(({ title, text }) => `${title}\n${clipped(text, limit)}`);
  const body = [`${mail.prompt}\n\n`, ...excerpts, mail.footer].join("\n\n").replace(/\r?\n/g, "\r\n");
  return `mailto:${reportAddress}?subject=${encodeURIComponent(mail.subject)}&body=${encodeURIComponent(body)}`;
}

/**
 * The link that opens the report in the student's mail app. Nothing is sent by LearnLayer: the student reads it, adds
 * to it and sends it. Long excerpts are shortened until the link fits.
 */
export function reportLink(mail: ReportMail): string {
  for (let limit = 800; limit > 20; limit = Math.floor(limit * 0.8)) {
    const candidate = link(mail, limit);
    if (candidate.length <= reportLinkLimit) return candidate;
  }
  return link({ ...mail, excerpts: [] }, 0);
}
