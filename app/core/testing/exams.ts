// Where the real exams are for the tests that read them: `exames/` at the root of the repository (outside git), or the folder `EXAMS_DIR` names,
// so a computer that keeps them elsewhere (a Mac) runs those tests too (Mac report 2026-11-23: 7 files were skipped).

export const examsDir = process.env.EXAMS_DIR ?? "../exames";

/** The path of exam `name` («EX-MatA635-F1-2026_net.pdf») in that folder. */
export function examPath(name: string): string {
  return `${examsDir.replace(/[/\\]+$/u, "")}/${name}`;
}
