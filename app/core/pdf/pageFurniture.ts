// A page's furniture: the running footer an exam prints on every page. Read with the page's text, it is not part of
// the question or the passage (`PDFQuestionRead.isPageFooter` @ 5701363).

/** «Prova 639.V1/1.ª F. • Página 6/ 14», «Page 3 of 12», «– 4 –»: not part of the text. */
export function isPageFooter(line: string): boolean {
  return /^Prova \d|P[aá]gina \d+\s*\/\s*\d+|^Page \d+ of \d+|^[–-]?\s*\d{1,2}\s*[–-]?$|^\d+\s*\/\s*\d+$/.test(
    line.trim(),
  );
}
